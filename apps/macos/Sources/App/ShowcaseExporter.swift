import SwiftUI
import AppKit
import ClassFlowCore
import WidgetKit
import UserNotifications

/// Headless Retina UI Showcase exporter (`--export-showcase <dir>`) that renders all 45 ClassFlow
/// macOS screens (Main Views, Popovers & Floating HUDs, Settings, Sheets & Widgets) using an
/// isolated temporary sandbox database (never touching user data, Keychain, or NotificationCenter).
@MainActor
public enum ShowcaseExporter {

    private final class ShowcaseNotificationProvider: NotificationServiceProtocol {
        func checkAccess() async -> Bool { true }
        func requestAccess() async throws -> Bool { true }
        func schedulePreClassAlerts(occurrences: [TimelineItem], offsetMinutes: Int) async {}
        func scheduleDailyBriefing(todayOccurrences: [TimelineItem], hour: Int, minute: Int) async {}
        func scheduleCalendarAlerts(events: [CalendarEvent], semesters: [Semester], exceptions: [ScheduleException]) async {}
        func authorizationStatusRaw() async -> Int { UNAuthorizationStatus.authorized.rawValue }
        func cancelClassAlerts() async {}
        func cancelAll() async {}
        func diagnosticStatus() async -> NotificationRuntimeStatus? {
            NotificationRuntimeStatus(
                authorization: UNAuthorizationStatus.authorized.rawValue,
                pendingCount: 28,
                calendarAlertCount: 6,
                nextCalendarAlerts: ["19:00 产品需求评审会 · 明德楼 302", "20:30 实验室例会 · 信息楼 B201"],
                plannedCalendarAlertCount: 6,
                acceptedCalendarAlertCount: 6,
                alertStyle: UNAlertStyle.alert.rawValue,
                soundSetting: UNNotificationSetting.enabled.rawValue,
                alertSetting: UNNotificationSetting.enabled.rawValue,
                timeSensitiveSetting: UNNotificationSetting.enabled.rawValue,
                courseAlertCount: 14,
                taskAlertCount: 3,
                briefingCount: 5,
                nextAlertsSummary: ["08:20 数据结构与算法", "14:00 操作系统原理"]
            )
        }
    }

    private struct ShowcaseEntry {
        let folder: String
        let filename: String
        let title: String
        let sourceView: String
        let cachyosTarget: String
        let size: CGSize
        let darkMode: Bool
        let studioBackdrop: Bool
        let makeView: (AppState, WidgetTimelinePayload, ImportPreview) -> AnyView
    }

    public static func run(outputDirectory: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let outURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("classflow-showcase-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: tempRoot)
        }

        do {
            try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

            let demo = buildDemoEnvironment(tempRoot: tempRoot)
            let appState = demo.appState
            let payload = demo.widgetPayload
            let importPreview = demo.importPreview
            let sampleCourseItem = demo.sampleCourseItem
            let sampleEventItem = demo.sampleEventItem
            let sampleCourse = demo.sampleCourse
            let sampleProfile = demo.sampleProfile
            let sampleRemindersCourse = demo.sampleCourseReminder
            let sampleRemindersEvent = demo.sampleEventAndFocusReminders

            let entries = buildEntries(
                sampleCourseItem: sampleCourseItem,
                sampleEventItem: sampleEventItem,
                sampleCourse: sampleCourse,
                sampleProfile: sampleProfile,
                courseReminders: sampleRemindersCourse,
                eventAndFocusReminders: sampleRemindersEvent
            )

            // Capture main windows at 1.5x (crisp & compact) and smaller sheets/popovers at 2.0x Retina
            for (index, entry) in entries.enumerated() {
                let folderURL = outURL.appendingPathComponent(entry.folder, isDirectory: true)
                try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

                // Reset transient per-shot theme tweaks
                appState.settings.themeMode = entry.darkMode ? "dark" : "light"
                appState.settings.usePureColorBackground = false
                appState.settings.wallpaperPreset = "aurora"

                let view = entry.makeView(appState, payload, importPreview)
                let scale: CGFloat = entry.size.width >= 900 ? 1.5 : 2.0
                let framedView: AnyView
                if entry.studioBackdrop {
                    framedView = AnyView(studioStage(darkMode: entry.darkMode) {
                        view
                    })
                } else {
                    framedView = view
                }

                let fileURL = folderURL.appendingPathComponent(entry.filename)
                try renderView(framedView, size: entry.size, scale: scale, darkMode: entry.darkMode, to: fileURL)
                print(String(format: "[Showcase %02d/%02d] %@", index + 1, entries.count, "\(entry.folder)/\(entry.filename)"))
            }

            let readmeText = buildShowcaseREADME(entries: entries)
            try readmeText.write(to: outURL.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
            print("Showcase export completed: \(entries.count) screens written to \(outURL.path)")
        } catch {
            fputs("Showcase export failed: \(error)\n", stderr)
            Foundation.exit(1)
        }
    }

    // MARK: - Demo Environment Seeding (Zero Real User Data)

    private struct DemoEnvironment {
        let appState: AppState
        let widgetPayload: WidgetTimelinePayload
        let importPreview: ImportPreview
        let sampleCourseItem: TimelineItem
        let sampleEventItem: TimelineItem
        let sampleCourse: Course
        let sampleProfile: TimetableProfile
        let sampleCourseReminder: [ScheduledReminder]
        let sampleEventAndFocusReminders: [ScheduledReminder]
    }

    private static func buildDemoEnvironment(tempRoot: URL) -> DemoEnvironment {
        let dbURL = tempRoot.appendingPathComponent("database.json")
        let widgetURL = tempRoot.appendingPathComponent("widget_data.json")
        let db = LocalDatabase(customURL: dbURL)
        let widgetStore = WidgetDataStore(customURL: widgetURL)
        let calService = EventKitCalendarService()
        let notifService = ShowcaseNotificationProvider()
        let coordinator = ReminderCoordinator(hudPresenter: FloatingReminderHUDController.shared)

        let calendar = Calendar.current
        let now = Date()
        let weekday = calendar.component(.weekday, from: now)
        let todayISOWeekday = (weekday == 1) ? 7 : (weekday - 1)
        let thisMonday = calendar.date(byAdding: .day, value: -(todayISOWeekday - 1), to: now) ?? now
        // Set semester start so today falls cleanly in Week 8
        let semStart = calendar.date(byAdding: .weekOfYear, value: -7, to: thisMonday) ?? now
        let semEnd = calendar.date(byAdding: .weekOfYear, value: 18, to: semStart) ?? now

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"

        let semesterId = UUID()
        let sections = Semester.standardDefaultSections
        let semester = Semester(
            id: semesterId,
            name: "2026-2027 第一学期",
            startDate: df.string(from: semStart),
            endDate: df.string(from: semEnd),
            totalWeeks: 20,
            sections: sections
        )

        func makeCourse(
            name: String,
            teacher: String,
            credit: Double,
            color: String,
            notes: String?,
            slots: [(day: Int, s: Int, e: Int, room: String, t: String?, pat: WeekPattern)]
        ) -> Course {
            let cid = UUID()
            let schedules = slots.map { slot in
                CourseSchedule(
                    courseId: cid,
                    dayOfWeek: slot.day,
                    startSection: slot.s,
                    endSection: slot.e,
                    classroom: slot.room,
                    teacher: slot.t ?? teacher,
                    weekPattern: slot.pat
                )
            }
            return Course(
                id: cid,
                semesterId: semesterId,
                name: name,
                teacher: teacher,
                credit: credit,
                color: color,
                notes: notes,
                schedules: schedules
            )
        }

        let patAll = WeekPattern(type: .all, startWeek: 1, endWeek: 16)
        let patOdd = WeekPattern(type: .odd, startWeek: 1, endWeek: 16)
        let patCustom = WeekPattern(type: .custom, startWeek: 10, endWeek: 18, customWeeks: [10, 11, 12, 13, 14, 15, 16])

        let cAlgo = makeCourse(
            name: "数据结构与算法",
            teacher: "陈致远",
            credit: 4.0,
            color: "#5B7FB5",
            notes: "重点复习红黑树与图论最短路径",
            slots: [
                (1, 1, 2, "一教 204", nil, patAll),
                (3, 3, 4, "计算机楼 A301", nil, patAll)
            ]
        )
        let cOS = makeCourse(
            name: "操作系统原理",
            teacher: "林静怡",
            credit: 3.5,
            color: "#56A3A6",
            notes: "实验四（虚拟内存分页）周六前提交",
            slots: [
                (2, 3, 4, "明德楼 108", nil, patAll),
                (4, 1, 2, "明德楼 108", nil, patAll)
            ]
        )
        let cML = makeCourse(
            name: "机器学习导论",
            teacher: "周子墨",
            credit: 3.0,
            color: "#8E7DBE",
            notes: "携带笔记本进行 PyTorch 实验",
            slots: [
                (2, 5, 6, "信息楼 B202", nil, patAll),
                (5, 3, 4, "信息楼 B202", nil, patAll)
            ]
        )
        let cSec = makeCourse(
            name: "人工智能安全",
            teacher: "张浩然",
            credit: 2.5,
            color: "#E37B75",
            notes: "对抗样本攻防实验",
            slots: [
                (1, 5, 6, "实验楼 C405", nil, patOdd),
                (4, 5, 6, "实验楼 C405", nil, patAll)
            ]
        )
        // Side-by-side overlapping elective on Day 3 Section 5-6 to demonstrate Google Calendar conflict splitting
        let cDB = makeCourse(
            name: "分布式数据库系统",
            teacher: "韩明哲",
            credit: 3.0,
            color: "#457B9D",
            notes: "Raft 共识协议专题讨论",
            slots: [(3, 5, 6, "一教 305", nil, patAll)]
        )
        let cDesign = makeCourse(
            name: "人机交互设计",
            teacher: "苏沐晴",
            credit: 2.0,
            color: "#E8A87C",
            notes: "桌面原型设计评审",
            slots: [(3, 5, 7, "艺术楼 210", nil, patAll)]
        )
        let cEnglish = makeCourse(
            name: "学术英语写作",
            teacher: "Dr. Emily",
            credit: 2.0,
            color: "#7BB38E",
            notes: "IEEE 论文摘要修改",
            slots: [(5, 7, 8, "外语楼 312", nil, patAll)]
        )
        // Non-current week course (weeks 10-16) shown dimmed in Week 8
        let cGraphics = makeCourse(
            name: "计算机图形学与着色器",
            teacher: "赵云深",
            credit: 2.5,
            color: "#C38D9E",
            notes: "第 10 周起开课（第 8 周半透明弱化提示）",
            slots: [(4, 7, 8, "图形实验室 501", nil, patCustom)]
        )

        let courses = [cAlgo, cOS, cML, cSec, cDB, cDesign, cEnglish, cGraphics]

        // Calendar events (recurring, timed, and all-day)
        let todayDateStr = df.string(from: now)
        let ev1Start = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: now) ?? now
        let ev1End = calendar.date(bySettingHour: 20, minute: 30, second: 0, of: now) ?? now
        let isoFormatter = ISO8601DateFormatter()
        let calGroupId = UUID()

        let evTeam = CalendarEvent(
            calendarId: calGroupId,
            semesterId: semesterId,
            title: "软件工程课程设计组会",
            startTime: isoFormatter.string(from: ev1Start),
            endTime: isoFormatter.string(from: ev1End),
            isAllDay: false,
            timeMode: "section",
            location: "创新工场 402",
            description: "对齐 macOS 与 CachyOS 双端 UI 交互细节",
            color: "#FF5A5F",
            startSection: 9,
            endSection: 10,
            alertMinutesBefore: 15,
            frequency: "weekly",
            startDate: df.string(from: semStart),
            endDate: df.string(from: semEnd)
        )

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let ev2Start = calendar.date(bySettingHour: 16, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        let ev2End = calendar.date(bySettingHour: 17, minute: 30, second: 0, of: tomorrow) ?? tomorrow
        let evSeminar = CalendarEvent(
            calendarId: calGroupId,
            semesterId: semesterId,
            title: "前沿系统架构学术报告",
            startTime: isoFormatter.string(from: ev2Start),
            endTime: isoFormatter.string(from: ev2End),
            isAllDay: false,
            timeMode: nil,
            location: "图书馆报告厅",
            description: "主讲：下一代内存安全内核实践",
            color: "#F59E0B",
            startSection: nil,
            endSection: nil,
            alertMinutesBefore: 10,
            frequency: "none",
            startDate: df.string(from: tomorrow),
            endDate: df.string(from: tomorrow)
        )

        let evAllDay = CalendarEvent(
            calendarId: calGroupId,
            semesterId: semesterId,
            title: "期中项目里程碑提交日",
            startTime: isoFormatter.string(from: calendar.startOfDay(for: now)),
            endTime: isoFormatter.string(from: calendar.startOfDay(for: now)),
            isAllDay: true,
            location: "在线教学平台",
            description: "提交设计文档与演示视频",
            color: "#0EA5E9",
            alertMinutesBefore: 0,
            frequency: "none",
            startDate: todayDateStr,
            endDate: todayDateStr
        )

        // Study Tasks
        let task1 = PomodoroTask(
            semesterId: semesterId,
            title: "完成红黑树删除平衡证明与 C++ 实现",
            courseId: cAlgo.id,
            courseName: cAlgo.name,
            estimatedPomodoros: 3,
            targetMinutes: 75,
            completedPomodoros: 1,
            totalFocusMinutes: 25,
            isCompleted: false,
            priority: .high,
            notes: "注意边界旋转节点颜色翻转",
            startDate: todayDateStr,
            dueDate: "\(df.string(from: tomorrow)) 22:00",
            frequency: "none"
        )
        let task2 = PomodoroTask(
            semesterId: semesterId,
            title: "整理操作系统进程调度实验报告",
            courseId: cOS.id,
            courseName: cOS.name,
            estimatedPomodoros: 2,
            targetMinutes: 50,
            completedPomodoros: 1,
            totalFocusMinutes: 25,
            isCompleted: false,
            priority: .medium,
            notes: "补齐 MLFQ 对比图表",
            dueDate: "\(df.string(from: tomorrow)) 18:00",
            frequency: "weekly"
        )
        let task3 = PomodoroTask(
            semesterId: semesterId,
            title: "精读 Transformer Attention Is All You Need",
            courseId: cML.id,
            courseName: cML.name,
            estimatedPomodoros: 2,
            targetMinutes: 45,
            completedPomodoros: 2,
            totalFocusMinutes: 50,
            isCompleted: true,
            priority: .low,
            completedAt: calendar.date(byAdding: .hour, value: -5, to: now)
        )

        // Generate 24 weeks of rich Pomodoro records for vibrant heatmap, trend & subject donut charts
        var records: [PomodoroRecord] = []
        let subjectNames = [cAlgo.name, cOS.name, cML.name, cDB.name, cEnglish.name]
        for dayOffset in 0..<150 {
            // Deterministic varied intensity pattern
            if (dayOffset * 7 + dayOffset / 3) % 5 == 0 { continue }
            let dayDate = calendar.date(byAdding: .day, value: -dayOffset, to: now) ?? now
            let sessionsToday = 1 + ((dayOffset * 3) % 3)
            for sIdx in 0..<sessionsToday {
                let subj = subjectNames[(dayOffset + sIdx) % subjectNames.count]
                let mins = [25, 45, 30, 25, 50][(dayOffset + sIdx) % 5]
                let completedAt = calendar.date(byAdding: .hour, value: -(2 + sIdx * 2), to: dayDate) ?? dayDate
                records.append(PomodoroRecord(
                    taskId: sIdx == 0 ? task1.id : task2.id,
                    taskTitle: sIdx == 0 ? task1.title : task2.title,
                    courseName: subj,
                    focusMode: sIdx % 2 == 0 ? .pomodoro : .countUp,
                    durationMinutes: mins,
                    completedAt: completedAt,
                    tag: subj
                ))
            }
        }

        let activeFocus = FocusSession(
            taskId: task1.id,
            title: task1.title,
            mode: .pomodoro,
            durationMinutes: 25,
            startedAt: now.addingTimeInterval(-640),
            accumulatedSeconds: 0,
            pausedAt: nil,
            courseId: cAlgo.id,
            courseName: cAlgo.name,
            location: "图书馆四楼研习室"
        )

        var settings = AppSettings()
        settings.wallpaperPreset = "aurora"
        settings.selectedTab = "timetable"
        settings.enableStudyModule = true
        settings.enableMenuBarExtra = true
        settings.enableFloatingFocusPill = true
        settings.enableClassAlerts = true
        settings.enableCalendarAlerts = true
        settings.enableDailyBriefing = true
        settings.enableTaskDueAlerts = true

        let defaultProfile = TimetableProfile(
            name: "高校标准作息（默认 12 节）",
            sections: sections,
            fixedDuration: false,
            sectionDurationMinutes: 45
        )
        let earlyEightSections: [SectionTime] = [
            SectionTime(section: 1, startTime: "08:00", endTime: "08:45"),
            SectionTime(section: 2, startTime: "08:55", endTime: "09:40"),
            SectionTime(section: 3, startTime: "10:00", endTime: "10:45"),
            SectionTime(section: 4, startTime: "10:55", endTime: "11:40"),
            SectionTime(section: 5, startTime: "14:00", endTime: "14:45"),
            SectionTime(section: 6, startTime: "14:55", endTime: "15:40"),
            SectionTime(section: 7, startTime: "16:00", endTime: "16:45"),
            SectionTime(section: 8, startTime: "16:55", endTime: "17:40"),
            SectionTime(section: 9, startTime: "19:00", endTime: "19:45"),
            SectionTime(section: 10, startTime: "19:55", endTime: "20:40"),
            SectionTime(section: 11, startTime: "20:50", endTime: "21:35"),
            SectionTime(section: 12, startTime: "21:45", endTime: "22:30")
        ]
        let earlyProfile = TimetableProfile(
            name: "早八紧凑作息（8:00 开课）",
            sections: earlyEightSections,
            fixedDuration: true,
            sectionDurationMinutes: 45
        )

        let payload = LocalDatabase.DatabasePayload(
            semesters: [semester],
            courses: courses,
            exceptions: [],
            settings: settings,
            calendarMappings: [],
            timetableProfiles: [defaultProfile, earlyProfile],
            activeProfileId: defaultProfile.id,
            pomodoroTasks: [task1, task2, task3],
            pomodoroRecords: records,
            calendarEvents: [evTeam, evSeminar, evAllDay],
            tombstones: [],
            focusSession: activeFocus
        )
        try? db.save(payload)

        let appState = AppState(
            database: db,
            calendarService: calService,
            notificationService: notifService,
            widgetDataStore: widgetStore,
            reminderCoordinator: coordinator
        )
        appState.selectedWeek = 8
        appState.selectedDayOfWeek = todayISOWeekday
        appState.isMainWindowVisible = true

        let occurrences = appState.currentWeekOccurrences
        let courseOcc = occurrences.first(where: { $0.sourceType == .course }) ?? TimelineItem(
            id: "demo-course",
            sourceType: .course,
            courseId: cAlgo.id,
            scheduleId: cAlgo.schedules.first?.id,
            title: cAlgo.name,
            location: "一教 204",
            date: todayDateStr,
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            startTime: "08:30",
            endTime: "10:15",
            weekNumber: 8,
            isCurrentWeek: true,
            color: cAlgo.color,
            teacher: cAlgo.teacher,
            notes: cAlgo.notes,
            credit: cAlgo.credit
        )
        let eventOcc = occurrences.first(where: { $0.sourceType == .calendarEvent && !$0.isAllDay }) ?? TimelineItem(
            id: "demo-event",
            sourceType: .calendarEvent,
            calendarEventId: evTeam.id,
            title: evTeam.title,
            location: evTeam.location,
            date: todayDateStr,
            dayOfWeek: todayISOWeekday,
            startSection: 9,
            endSection: 10,
            startTime: "19:00",
            endTime: "20:30",
            weekNumber: 8,
            isCurrentWeek: true,
            color: evTeam.color,
            notes: evTeam.description
        )

        let widgetItems = [
            WidgetCourseItem(
                id: cAlgo.id.uuidString,
                title: "数据结构与算法",
                location: "一教 204",
                teacher: "陈致远",
                startTime: "08:30",
                endTime: "10:15",
                startSection: 1,
                endSection: 2,
                colorHex: cAlgo.color,
                isOngoing: true,
                minutesUntilStart: nil
            ),
            WidgetCourseItem(
                id: cOS.id.uuidString,
                title: "操作系统原理",
                location: "明德楼 108",
                teacher: "林静怡",
                startTime: "10:35",
                endTime: "12:20",
                startSection: 3,
                endSection: 4,
                colorHex: cOS.color,
                isOngoing: false,
                minutesUntilStart: 25
            ),
            WidgetCourseItem(
                id: cML.id.uuidString,
                title: "机器学习导论",
                location: "信息楼 B202",
                teacher: "周子墨",
                startTime: "14:00",
                endTime: "15:45",
                startSection: 5,
                endSection: 6,
                colorHex: cML.color,
                isOngoing: false,
                minutesUntilStart: 185
            ),
            WidgetCourseItem(
                id: evTeam.id.uuidString,
                title: "软件工程课程设计组会",
                location: "创新工场 402",
                teacher: nil,
                startTime: "19:00",
                endTime: "20:30",
                startSection: 9,
                endSection: 10,
                colorHex: evTeam.color,
                isOngoing: false,
                minutesUntilStart: 485
            )
        ]

        let dayLabels = ["一", "二", "三", "四", "五", "六", "日"]
        let weekDates = appState.currentWeekDates
        let weekScheds: [WidgetDaySchedule] = (1...7).map { (d: Int) -> WidgetDaySchedule in
            let dStr = d - 1 < weekDates.count ? weekDates[d - 1] : todayDateStr
            let itemsForDay = occurrences.filter { $0.dayOfWeek == d && !$0.isAllDay }.map { item in
                WidgetCourseItem(
                    id: item.id,
                    title: item.title,
                    location: item.location,
                    teacher: item.teacher,
                    startTime: item.startTime ?? "08:30",
                    endTime: item.endTime ?? "09:30",
                    startSection: item.startSection,
                    endSection: item.endSection,
                    colorHex: item.color,
                    isOngoing: false,
                    minutesUntilStart: nil
                )
            }
            return WidgetDaySchedule(id: d, dayName: dayLabels[d - 1], dateString: dStr, courses: itemsForDay)
        }

        let widgetPayload = WidgetTimelinePayload(
            semesterName: semester.name,
            currentWeek: 8,
            todayDateString: todayDateStr,
            nextClass: widgetItems[1],
            todayClasses: widgetItems,
            weekSchedule: weekScheds,
            lastUpdated: isoFormatter.string(from: now)
        )
        try? widgetStore.save(widgetPayload)

        let preview = ImportPreview(
            semestersCount: 1,
            semesterNames: ["2026-2027 第一学期"],
            totalCoursesCount: 8,
            newCoursesCount: 6,
            conflictingCoursesCount: 2,
            exceptionsCount: 1,
            calendarEventsCount: 3
        )

        let courseReminder = [
            ScheduledReminder(
                id: "showcase_course_reminder",
                category: .course,
                title: "数据结构与算法",
                subtitle: "陈致远 · 第 1-2 节",
                body: "10 分钟后开始上课，请携带实验讲义前往一教 204。",
                fireDate: now.addingTimeInterval(600),
                eventStartDate: now.addingTimeInterval(600),
                startTimeText: "08:30",
                location: "一教 204",
                colorHex: "#5B7FB5",
                targetTab: "timetable",
                sourceId: cAlgo.id.uuidString,
                isStartAlert: false,
                allowsSnooze: true
            )
        ]

        let eventAndFocusReminders = [
            ScheduledReminder(
                id: "showcase_event_reminder",
                category: .calendarEvent,
                title: "软件工程课程设计组会",
                subtitle: "即将开始 · 周日程",
                body: "会议即将开始，已定位到今日课表与讨论文档。",
                fireDate: now,
                eventStartDate: now,
                startTimeText: "19:00",
                location: "创新工场 402",
                colorHex: "#FF5A5F",
                targetTab: "timetable",
                sourceId: evTeam.id.uuidString,
                isStartAlert: true,
                allowsSnooze: true
            ),
            ScheduledReminder(
                id: "showcase_focus_complete",
                category: .focusComplete,
                title: "专注时间到 · 完成 25 分钟番茄钟",
                subtitle: "数据结构与算法",
                body: "已完成「红黑树删除平衡证明」，建议休息 5 分钟。",
                fireDate: now,
                colorHex: "#10B981",
                targetTab: "study",
                isStartAlert: false,
                allowsSnooze: false
            )
        ]

        return DemoEnvironment(
            appState: appState,
            widgetPayload: widgetPayload,
            importPreview: preview,
            sampleCourseItem: courseOcc,
            sampleEventItem: eventOcc,
            sampleCourse: cAlgo,
            sampleProfile: defaultProfile,
            sampleCourseReminder: courseReminder,
            sampleEventAndFocusReminders: eventAndFocusReminders
        )
    }

    // MARK: - Screen Catalog (45 Screens)

    private static func buildEntries(
        sampleCourseItem: TimelineItem,
        sampleEventItem: TimelineItem,
        sampleCourse: Course,
        sampleProfile: TimetableProfile,
        courseReminders: [ScheduledReminder],
        eventAndFocusReminders: [ScheduledReminder]
    ) -> [ShowcaseEntry] {
        let countUpPausedSession = FocusSession(
            taskId: nil,
            title: "阅读《深入理解计算机系统》",
            mode: .countUp,
            durationMinutes: 45,
            startedAt: Date().addingTimeInterval(-1980),
            accumulatedSeconds: 1842,
            pausedAt: Date(),
            courseId: nil,
            courseName: nil,
            location: nil
        )

        var list: [ShowcaseEntry] = []

        // 1. Main Windows (9)
        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "01_timetable_week_light.png",
            title: "主窗口 · 课程周视图（浅色 + 悬浮底栏胶囊）",
            sourceView: "MainWindowView / TimetableGridView", cachyosTarget: "ui/MainWindow.qml + TimetableGridView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "timetable"
            state.timetableDisplayMode = .week
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "02_timetable_week_dark.png",
            title: "主窗口 · 课程周视图（深色模式）",
            sourceView: "MainWindowView / TimetableGridView", cachyosTarget: "ui/MainWindow.qml + TimetableGridView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "timetable"
            state.timetableDisplayMode = .week
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "03_timetable_day_light.png",
            title: "主窗口 · 课程日视图（复用统一星期表头与当前时间线）",
            sourceView: "MainWindowView / TimetableGridView (.day)", cachyosTarget: "ui/timetable/TimetableGridView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "timetable"
            state.timetableDisplayMode = .day
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "04_agenda_today_light.png",
            title: "主窗口 · 今日日程视图（浅色）",
            sourceView: "TodayAgendaTimelineView", cachyosTarget: "ui/agenda/TodayAgendaView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "schedule"
            state.timetableDisplayMode = .week
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "05_agenda_today_dark.png",
            title: "主窗口 · 今日日程视图（深色）",
            sourceView: "TodayAgendaTimelineView", cachyosTarget: "ui/agenda/TodayAgendaView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "schedule"
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "06_study_focus_running_light.png",
            title: "主窗口 · 学习专注计时（番茄钟运行态 + 已专注/剩余双指标）",
            sourceView: "StudyFocusView (running)", cachyosTarget: "ui/study/StudyFocusView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "study"
            return AnyView(MainWindowView(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "07_study_focus_idle_dark.png",
            title: "主窗口 · 学习专注计时（深色准备态）",
            sourceView: "StudyFocusView (idle dark)", cachyosTarget: "ui/study/StudyFocusView.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            let saved = state.focusSession
            state.focusSession = nil
            state.settings.selectedTab = "study"
            return AnyView(
                MainWindowView(appState: state)
                    .onDisappear { state.focusSession = saved }
            )
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "08_study_statistics_light.png",
            title: "主窗口 · 专注统计与 24 周热力图（浅色）",
            sourceView: "StudyFocusView (.statistics) / PomodoroStatisticsView", cachyosTarget: "ui/study/StudyStatsPanel.qml",
            size: CGSize(width: 1080, height: 740), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "study"
            return AnyView(
                ZStack(alignment: .bottom) {
                    StudyFocusView(appState: state, isTabActive: true, initialSubTab: .statistics)
                    WakeUpTabBar(selectedTab: .constant("study"), showStudyTab: true, onTabSelected: { _ in })
                        .padding(.bottom, 12)
                }
                .background { WallpaperBackgroundView(settings: state.settings) }
            )
        })

        list.append(ShowcaseEntry(
            folder: "01_main_windows", filename: "09_study_statistics_dark.png",
            title: "主窗口 · 专注统计与 24 周热力图（深色）",
            sourceView: "StudyFocusView (.statistics) / PomodoroStatisticsView", cachyosTarget: "ui/study/StudyStatsPanel.qml",
            size: CGSize(width: 1080, height: 740), darkMode: true, studioBackdrop: false
        ) { state, _, _ in
            state.settings.selectedTab = "study"
            return AnyView(
                ZStack(alignment: .bottom) {
                    StudyFocusView(appState: state, isTabActive: true, initialSubTab: .statistics)
                    WakeUpTabBar(selectedTab: .constant("study"), showStudyTab: true, onTabSelected: { _ in })
                        .padding(.bottom, 12)
                }
                .background { WallpaperBackgroundView(settings: state.settings) }
            )
        })

        // 2. Popovers & Floating HUDs (10)
        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "10_menubar_companion_light.png",
            title: "菜单栏 / 托盘伴侣弹窗（浅色）",
            sourceView: "MenuBarCompanionView", cachyosTarget: "ui/companion/TrayCompanionPopup.qml",
            size: CGSize(width: 360, height: 590), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                MenuBarCompanionView(appState: state)
                    .frame(width: 300)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "11_menubar_companion_dark.png",
            title: "菜单栏 / 托盘伴侣弹窗（深色）",
            sourceView: "MenuBarCompanionView", cachyosTarget: "ui/companion/TrayCompanionPopup.qml",
            size: CGSize(width: 360, height: 590), darkMode: true, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                MenuBarCompanionView(appState: state)
                    .frame(width: 300)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "12_course_detail_popover_course.png",
            title: "课程详情贴卡 Popover（含学分、调课/停课/专注/三级删除）",
            sourceView: "CourseDetailPopoverContent / CoursePopoverView", cachyosTarget: "ui/timetable/CoursePopover.qml",
            size: CGSize(width: 390, height: 420), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                CourseDetailPopoverContent(appState: state, item: sampleCourseItem)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "13_course_detail_popover_event.png",
            title: "日程详情贴卡 Popover（支持跳转编辑与直接开始专注）",
            sourceView: "CourseDetailPopoverContent (event)", cachyosTarget: "ui/timetable/CoursePopover.qml",
            size: CGSize(width: 390, height: 390), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                CourseDetailPopoverContent(appState: state, item: sampleEventItem)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "14_week_and_semester_popover.png",
            title: "顶栏周次与学期切换弹出层",
            sourceView: "WakeUpWeekPopoverView", cachyosTarget: "ui/toolbar/MainToolbar.qml (weekPopup)",
            size: CGSize(width: 420, height: 500), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                WakeUpWeekPopoverView(appState: state, isPresented: .constant(true))
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "15_quick_actions_popover.png",
            title: "右上角「快捷功能与设置」六宫格弹出层",
            sourceView: "WakeUpQuickGridPopover", cachyosTarget: "ui/toolbar/MainToolbar.qml (quickMenu)",
            size: CGSize(width: 360, height: 290), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            AnyView(
                WakeUpQuickGridPopover(appState: state, isPresented: .constant(true))
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            )
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "16_floating_reminder_hud_course.png",
            title: "非抢焦点磨砂悬浮提醒卡（课前提醒：查看 / 推迟 5 分钟 / 关闭）",
            sourceView: "FloatingReminderHUDController", cachyosTarget: "platform/NotificationService + ReminderOverlay",
            size: CGSize(width: 430, height: 240), darkMode: false, studioBackdrop: true
        ) { _, _, _ in
            FloatingReminderHUDController.makeShowcaseView(reminders: courseReminders)
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "17_floating_reminder_hud_event_and_focus.png",
            title: "非抢焦点磨砂悬浮提醒卡（日程准点 + 专注完成多卡堆叠）",
            sourceView: "FloatingReminderHUDController (stack)", cachyosTarget: "platform/NotificationService + ReminderOverlay",
            size: CGSize(width: 430, height: 420), darkMode: true, studioBackdrop: true
        ) { _, _, _ in
            FloatingReminderHUDController.makeShowcaseView(reminders: eventAndFocusReminders)
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "18_floating_focus_pill_running.png",
            title: "桌面迷你悬浮专注胶囊（304×56 · 番茄钟运行态）",
            sourceView: "FocusFloatingHUDController", cachyosTarget: "Waybar 专注状态 + 桌面悬浮胶囊",
            size: CGSize(width: 380, height: 130), darkMode: false, studioBackdrop: true
        ) { state, _, _ in
            let session = state.focusSession ?? FocusSession(
                title: "红黑树证明", mode: .pomodoro, durationMinutes: 25,
                startedAt: Date().addingTimeInterval(-600), accumulatedSeconds: 0
            )
            return FocusFloatingHUDController.makeShowcaseView(session: session, targetMinutes: 75)
        })

        list.append(ShowcaseEntry(
            folder: "02_popovers_and_huds", filename: "19_floating_focus_pill_paused_countup.png",
            title: "桌面迷你悬浮专注胶囊（304×56 · 正向计时已暂停态）",
            sourceView: "FocusFloatingHUDController (paused count-up)", cachyosTarget: "Waybar 专注状态 + 桌面悬浮胶囊",
            size: CGSize(width: 380, height: 130), darkMode: true, studioBackdrop: true
        ) { _, _, _ in
            FocusFloatingHUDController.makeShowcaseView(session: countUpPausedSession, targetMinutes: 45)
        })

        // 3. Settings Windows (7)
        let settingsSize = CGSize(width: 660, height: 600)
        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "20_settings_general.png",
            title: "偏好设置 · 通用（外观主题、菜单栏、学习模块、快速定制）",
            sourceView: "SettingsView (general)", cachyosTarget: "ui/settings/SettingsDialog.qml",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "general", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "21_settings_general_dark.png",
            title: "偏好设置 · 通用（深色模式）",
            sourceView: "SettingsView (general dark)", cachyosTarget: "ui/settings/SettingsDialog.qml",
            size: settingsSize, darkMode: true, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "general", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "22_settings_ai_chatgpt.png",
            title: "偏好设置 · AI / ChatGPT 与本地 MCP 接入",
            sourceView: "SettingsView / AISettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (AI/MCP)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "ai", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "23_settings_calendar.png",
            title: "偏好设置 · 系统日历同步与历史取消维护",
            sourceView: "SettingsView / CalendarSettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (Calendar)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "calendar", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "24_settings_notifications.png",
            title: "偏好设置 · 通知（课前+准点提醒、悬浮卡片、10项音效试听与诊断）",
            sourceView: "SettingsView / NotificationSettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (Notifications)",
            size: CGSize(width: 660, height: 680), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "notifications", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "25_settings_sync.png",
            title: "偏好设置 · BYOC 云同步（S3 / WebDAV 配置与连接状态）",
            sourceView: "SettingsView / SyncSettingsTab", cachyosTarget: "ui/settings/SettingsDialog.qml (Sync)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "sync", onDismiss: {})) })

        list.append(ShowcaseEntry(
            folder: "03_settings", filename: "26_settings_about.png",
            title: "偏好设置 · 关于 ClassFlow（动态版本与技术栈信息）",
            sourceView: "SettingsView (about)", cachyosTarget: "ui/settings/SettingsDialog.qml (About)",
            size: settingsSize, darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(SettingsView(appState: state, initialCategory: "about", onDismiss: {})) })

        // 4. Sheets & Dialogs (17)
        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "27_entity_manager_courses.png",
            title: "事项管理弹窗 · 课程列表",
            sourceView: "UnifiedEntityManagerSheet (.courses)", cachyosTarget: "ui/dialogs/EntityManagerDialog.qml",
            size: CGSize(width: 560, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(UnifiedEntityManagerSheet(appState: state, initialTab: .courses)) })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "28_entity_manager_events.png",
            title: "事项管理弹窗 · 日程列表",
            sourceView: "UnifiedEntityManagerSheet (.schedules)", cachyosTarget: "ui/dialogs/EntityManagerDialog.qml",
            size: CGSize(width: 560, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(UnifiedEntityManagerSheet(appState: state, initialTab: .schedules)) })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "29_entity_manager_tasks.png",
            title: "事项管理弹窗 · 待办列表",
            sourceView: "UnifiedEntityManagerSheet (.tasks)", cachyosTarget: "ui/dialogs/EntityManagerDialog.qml",
            size: CGSize(width: 560, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in AnyView(UnifiedEntityManagerSheet(appState: state, initialTab: .tasks)) })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "30_course_add_sheet.png",
            title: "添加课程弹窗（学分、多时段、独立教师/教室与周次矩阵）",
            sourceView: "CourseAddSheet", cachyosTarget: "ui/dialogs/CourseEditDialog.qml",
            size: CGSize(width: 500, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(CourseAddSheet(
                semesterId: state.currentSemester?.id ?? UUID(),
                availableSections: state.currentSemester?.sections ?? Semester.standardDefaultSections,
                totalWeeks: state.currentSemester?.totalWeeks ?? 20,
                defaultDayOfWeek: 1,
                initialSlot: (dayOfWeek: 2, startSection: 5, endSection: 6),
                courseNameSuggestions: ["数据结构与算法", "操作系统原理"],
                teacherSuggestions: ["陈致远", "林静怡"],
                classroomSuggestions: ["一教 204", "明德楼 108"],
                onSave: { _ in },
                onDismiss: {}
            ))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "31_course_edit_sheet.png",
            title: "编辑课程弹窗（全课程 / 仅临时调课双模式）",
            sourceView: "CourseEditSheet", cachyosTarget: "ui/dialogs/CourseEditDialog.qml",
            size: CGSize(width: 500, height: 600), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(CourseEditSheet(
                course: sampleCourse,
                occurrence: sampleCourseItem,
                initialMode: .fullCourse,
                availableSections: state.currentSemester?.sections ?? Semester.standardDefaultSections,
                totalWeeks: state.currentSemester?.totalWeeks ?? 20,
                courseNameSuggestions: ["数据结构与算法"],
                teacherSuggestions: ["陈致远"],
                classroomSuggestions: ["一教 204"],
                onSaveCourse: { _ in },
                onApplyMutation: nil,
                onDismiss: {}
            ))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "32_schedule_event_create_sheet.png",
            title: "新建日程弹窗（节次/具体时间、重复规律、提醒与颜色）",
            sourceView: "ScheduleItemCreateSheet (.event)", cachyosTarget: "ui/dialogs/ScheduleItemDialog.qml",
            size: CGSize(width: 480, height: 580), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(ScheduleItemCreateSheet(appState: state, initialMode: .event, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "33_schedule_task_create_sheet.png",
            title: "新建待办弹窗（同一整合面板切换至待办模式）",
            sourceView: "ScheduleItemCreateSheet (.task)", cachyosTarget: "ui/dialogs/ScheduleItemDialog.qml",
            size: CGSize(width: 480, height: 580), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(ScheduleItemCreateSheet(appState: state, initialMode: .task, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "34_pomodoro_task_create_sheet.png",
            title: "学习页快捷新建专注待办弹窗",
            sourceView: "PomodoroTaskCreateSheet", cachyosTarget: "ui/dialogs/ScheduleItemDialog.qml",
            size: CGSize(width: 480, height: 560), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(PomodoroTaskCreateSheet(appState: state, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "35_timetable_appearance_sheet.png",
            title: "课表外观与皮肤定制弹窗",
            sourceView: "TimetableAppearanceSheet", cachyosTarget: "ui/settings/AppearanceDialog.qml",
            size: CGSize(width: 520, height: 680), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(TimetableAppearanceSheet(appState: state, isPresented: .constant(true)))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "36_timetable_profiles_sheet.png",
            title: "作息时间表方案管理弹窗",
            sourceView: "TimetableProfilesSheet", cachyosTarget: "ui/settings/TimetableProfilesDialog.qml",
            size: CGSize(width: 480, height: 560), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(TimetableProfilesSheet(appState: state, isPresented: .constant(true)))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "37_timetable_profile_edit_sheet.png",
            title: "编辑作息时间表弹窗（每节起止时间与固定时长联动）",
            sourceView: "TimetableProfileEditSheet", cachyosTarget: "ui/settings/TimetableProfilesDialog.qml",
            size: CGSize(width: 480, height: 600), darkMode: false, studioBackdrop: false
        ) { _, _, _ in
            AnyView(TimetableProfileEditSheet(profile: sampleProfile, onSave: { _ in }, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "38_section_time_edit_sheet.png",
            title: "当前学期逐节上课时间微调弹窗",
            sourceView: "SectionTimeEditSheet", cachyosTarget: "ui/settings/SemesterSectionsDialog.qml",
            size: CGSize(width: 520, height: 480), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(SectionTimeEditSheet(appState: state, targetSemester: state.currentSemester))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "39_semester_manage_sheet.png",
            title: "学期课表管理弹窗",
            sourceView: "SemesterManageSheet", cachyosTarget: "ui/dialogs/SemesterManagerDialog.qml",
            size: CGSize(width: 600, height: 440), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(SemesterManageSheet(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "40_semester_create_sheet.png",
            title: "新建学期课表弹窗",
            sourceView: "SemesterCreateSheet", cachyosTarget: "ui/dialogs/SemesterCreateDialog.qml",
            size: CGSize(width: 440, height: 340), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(SemesterCreateSheet(appState: state))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "41_import_preview_sheet.png",
            title: "导入 .classflow 备份文件预检与合并确认弹窗",
            sourceView: "ImportPreviewSheet", cachyosTarget: "ui/dialogs/ImportPreviewDialog.qml",
            size: CGSize(width: 480, height: 480), darkMode: false, studioBackdrop: false
        ) { _, _, preview in
            AnyView(ImportPreviewSheet(preview: preview, onConfirm: { _ in }, onDismiss: {}))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "42_paste_json_import_sheet.png",
            title: "粘贴教务 JSON 导入弹窗（兼容 WakeUp / AISchedule）",
            sourceView: "PasteJSONImportSheet", cachyosTarget: "ui/dialogs/ImportPreviewDialog.qml",
            size: CGSize(width: 480, height: 440), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(PasteJSONImportSheet(
                appState: state,
                isPresented: .constant(true),
                initialText: "[{\"courseName\":\"编译原理\",\"teacher\":\"李教授\",\"classroom\":\"A201\",\"startSection\":1,\"endSection\":2,\"dayOfWeek\":1}]"
            ))
        })

        list.append(ShowcaseEntry(
            folder: "04_sheets_and_dialogs", filename: "43_widgets_sheet.png",
            title: "桌面与通知中心小组件实时预览弹窗",
            sourceView: "WidgetSettingsTab", cachyosTarget: "Waybar + Plasma 6 小组件预览",
            size: CGSize(width: 580, height: 620), darkMode: false, studioBackdrop: false
        ) { state, _, _ in
            AnyView(
                VStack(spacing: 0) {
                    ClassFlowSheetHeader(title: "桌面与通知中心小组件", onDismiss: {})
                    WidgetSettingsTab(appState: state)
                }
                .frame(width: 580, height: 620)
            )
        })

        // 5. Widget Gallery (2)
        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "44_widgets_gallery_light.png",
            title: "桌面与通知中心小组件全家桶（Small / Medium / Large · 浅色）",
            sourceView: "NextClassWidgetView / TodayClassesWidgetView / WeekOverviewWidgetView",
            cachyosTarget: "Plasma 6 Widget + Waybar",
            size: CGSize(width: 900, height: 400), darkMode: false, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(widgetGalleryView(payload: payload, darkMode: false))
        })

        list.append(ShowcaseEntry(
            folder: "05_widgets", filename: "45_widgets_gallery_dark.png",
            title: "桌面与通知中心小组件全家桶（Small / Medium / Large · 深色）",
            sourceView: "NextClassWidgetView / TodayClassesWidgetView / WeekOverviewWidgetView",
            cachyosTarget: "Plasma 6 Widget + Waybar",
            size: CGSize(width: 900, height: 400), darkMode: true, studioBackdrop: true
        ) { _, payload, _ in
            AnyView(widgetGalleryView(payload: payload, darkMode: true))
        })

        return list
    }

    // MARK: - Composition Helpers

    @ViewBuilder
    private static func studioStage<Content: View>(darkMode: Bool, @ViewBuilder content: () -> Content) -> some View {
        ZStack {
            LinearGradient(
                colors: darkMode
                    ? [Color(hex: "#121826"), Color(hex: "#1E293B"), Color(hex: "#0F172A")]
                    : [Color(hex: "#E6EEF9"), Color(hex: "#EDF3FC"), Color(hex: "#E5EFEA")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            content()
                .padding(20)
        }
    }

    @ViewBuilder
    private static func widgetGalleryView(payload: WidgetTimelinePayload, darkMode: Bool) -> some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 16) {
                NextClassWidgetView(payload: payload)
                    .frame(width: 155, height: 155)
                    .background(WidgetFrostedBackground())
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)

                TodayClassesWidgetView(payload: payload)
                    .frame(width: 325, height: 155)
                    .background(WidgetFrostedBackground())
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)
            }

            WeekOverviewWidgetView(payload: payload, explicitFamily: .systemLarge)
                .frame(width: 325, height: 326)
                .background(WidgetFrostedBackground())
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(darkMode ? 0.16 : 0.45), lineWidth: 1)
                )
                .shadow(color: .black.opacity(darkMode ? 0.35 : 0.14), radius: 12, y: 5)
        }
    }

    // MARK: - Off-Screen Window Renderer

    private static func renderView(
        _ view: AnyView,
        size: CGSize,
        scale: CGFloat,
        darkMode: Bool,
        to url: URL
    ) throws {
        let appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        let colorScheme: ColorScheme = darkMode ? .dark : .light
        let wrapped = view
            .preferredColorScheme(colorScheme)
            .frame(width: size.width, height: size.height)

        let window = NSWindow(
            contentRect: NSRect(x: -12000, y: -12000, width: size.width, height: size.height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.isOpaque = false
        window.backgroundColor = darkMode ? NSColor(calibratedWhite: 0.10, alpha: 1.0) : NSColor.windowBackgroundColor

        let hostingView = NSHostingView(rootView: wrapped)
        hostingView.appearance = appearance
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: size)
        window.contentView = hostingView

        // Keep window off-screen while giving WindowServer & SwiftUI .onAppear/.task cycles to settle cleanly
        window.orderFrontRegardless()
        for _ in 0..<4 {
            hostingView.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        }

        let pixelW = max(1, Int((size.width * scale).rounded()))
        let pixelH = max(1, Int((size.height * scale).rounded()))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            window.orderOut(nil)
            throw NSError(domain: "ShowcaseExporter", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
        }
        rep.size = size

        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        window.orderOut(nil)
        window.contentView = nil

        guard let pngData = rep.representation(using: .png, properties: [.interlaced: false]) else {
            throw NSError(domain: "ShowcaseExporter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
        }
        try pngData.write(to: url, options: .atomic)
    }

    // MARK: - Index README Generation

    private static func buildShowcaseREADME(entries: [ShowcaseEntry]) -> String {
        var lines: [String] = []
        lines.append("# ClassFlow macOS 完整界面视觉展示与双端对齐参考库 (Build 40 · \(entries.count) Screens)")
        lines.append("")
        lines.append("> 本图库由真实生产 SwiftUI / AppKit 组件通过 `--export-showcase` 在隔离沙箱数据源下高分渲染生成，涵盖全部主窗口、弹出层、悬浮 HUD、偏好设置、编辑弹层与桌面小组件，供效果展示及 **CachyOS / Arch Linux (Qt 6 / QML / Kirigami 6)** 端实现双端交互与视觉一致时逐项比对。")
        lines.append("")
        lines.append("## 目录分组总览")
        lines.append("")
        lines.append("- [`01_main_windows/`](01_main_windows/) — 主窗口核心视图（课程周/日视图、今日日程、专注计时、统计与热力图，浅/深色）")
        lines.append("- [`02_popovers_and_huds/`](02_popovers_and_huds/) — 菜单栏伴侣、贴卡详情 Popover、周次与快捷六宫格、非抢焦点提醒 HUD 与悬浮专注胶囊")
        lines.append("- [`03_settings/`](03_settings/) — 偏好设置全部分类（通用、AI / ChatGPT、日历、通知、云同步、关于）")
        lines.append("- [`04_sheets_and_dialogs/`](04_sheets_and_dialogs/) — 全部二级功能弹窗（事项管理、课程/日程/待办编辑、外观与作息表、学期管理、导入预览、小组件配置）")
        lines.append("- [`05_widgets/`](05_widgets/) — 桌面与通知中心小组件全家桶（Small / Medium / Large 浅/深色）")
        lines.append("")

        let folderNames: [(String, String)] = [
            ("01_main_windows", "1. 主窗口核心界面 (Main Windows)"),
            ("02_popovers_and_huds", "2. 弹出层与桌面悬浮 HUD (Popovers & Floating HUDs)"),
            ("03_settings", "3. 偏好设置窗口 (Preferences Window)"),
            ("04_sheets_and_dialogs", "4. 功能编辑与管理弹窗 (Sheets & Dialogs)"),
            ("05_widgets", "5. 桌面与通知中心小组件 (Widgets)")
        ]

        for (folder, heading) in folderNames {
            lines.append("## \(heading)")
            lines.append("")
            lines.append("| 截图文件 | 界面说明 | macOS 源视图 | 对应 CachyOS 目标 |")
            lines.append("| :--- | :--- | :--- | :--- |")
            for e in entries where e.folder == folder {
                let rel = "\(e.folder)/\(e.filename)"
                lines.append("| [`\(e.filename)`](\(rel)) | \(e.title) | `\(e.sourceView)` | `\(e.cachyosTarget)` |")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
