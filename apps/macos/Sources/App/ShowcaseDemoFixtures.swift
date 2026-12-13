import Foundation
import ClassFlowCore

@MainActor
struct ShowcaseDemoEnvironment {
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

@MainActor
enum ShowcaseDemoFixtures {

    static func buildDemoEnvironment(
        tempRoot: URL,
        notificationService: any NotificationServiceProtocol
    ) -> ShowcaseDemoEnvironment {
        let dbURL = tempRoot.appendingPathComponent("database.json")
        let widgetURL = tempRoot.appendingPathComponent("widget_data.json")
        let db = LocalDatabase(customURL: dbURL)
        let widgetStore = WidgetDataStore(customURL: widgetURL)
        let calService = EventKitCalendarService()
        let coordinator = ReminderCoordinator(hudPresenter: FloatingReminderHUDController.shared)

        let calendar = Calendar.current
        let now = Date()
        let weekday = calendar.component(.weekday, from: now)
        let todayISOWeekday = (weekday == 1) ? 7 : (weekday - 1)
        let thisMonday = calendar.date(byAdding: .day, value: -(todayISOWeekday - 1), to: now) ?? now
        // Set semester start so today falls cleanly in Week 8
        let semStart = calendar.date(byAdding: .weekOfYear, value: -7, to: thisMonday) ?? now
        let semEnd = calendar.date(byAdding: .weekOfYear, value: 18, to: semStart) ?? now

        let todayDateStr = SharedFormatters.formatYYYYMMDD(now)
        let semStartStr = SharedFormatters.formatYYYYMMDD(semStart)
        let semEndStr = SharedFormatters.formatYYYYMMDD(semEnd)

        let semesterId = UUID()
        let sections = Semester.standardDefaultSections
        let semester = Semester(
            id: semesterId,
            name: "2026-2027 第一学期",
            startDate: semStartStr,
            endDate: semEndStr,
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
        let ev1Start = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: now) ?? now
        let ev1End = calendar.date(bySettingHour: 20, minute: 30, second: 0, of: now) ?? now
        let calGroupId = UUID()

        let evTeam = CalendarEvent(
            calendarId: calGroupId,
            semesterId: semesterId,
            title: "软件工程课程设计组会",
            startTime: SharedFormatters.iso8601String(from: ev1Start),
            endTime: SharedFormatters.iso8601String(from: ev1End),
            isAllDay: false,
            timeMode: "sections",
            location: "创新工场 402",
            description: "对齐 macOS 与 CachyOS 双端 UI 交互细节",
            color: "#FF5A5F",
            startSection: 9,
            endSection: 10,
            alertMinutesBefore: 15,
            frequency: "weekly",
            startDate: semStartStr,
            endDate: semEndStr
        )

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let tomorrowStr = SharedFormatters.formatYYYYMMDD(tomorrow)
        let ev2Start = calendar.date(bySettingHour: 16, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        let ev2End = calendar.date(bySettingHour: 17, minute: 30, second: 0, of: tomorrow) ?? tomorrow
        let evSeminar = CalendarEvent(
            calendarId: calGroupId,
            semesterId: semesterId,
            title: "前沿系统架构学术报告",
            startTime: SharedFormatters.iso8601String(from: ev2Start),
            endTime: SharedFormatters.iso8601String(from: ev2End),
            isAllDay: false,
            timeMode: nil,
            location: "图书馆报告厅",
            description: "主讲：下一代内存安全内核实践",
            color: "#F59E0B",
            startSection: nil,
            endSection: nil,
            alertMinutesBefore: 10,
            frequency: "none",
            startDate: tomorrowStr,
            endDate: tomorrowStr
        )

        let evAllDay = CalendarEvent(
            calendarId: calGroupId,
            semesterId: semesterId,
            title: "期中项目里程碑提交日",
            startTime: SharedFormatters.iso8601String(from: calendar.startOfDay(for: now)),
            endTime: SharedFormatters.iso8601String(from: calendar.startOfDay(for: now)),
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
            dueDate: "\(tomorrowStr) 22:00",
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
            dueDate: "\(tomorrowStr) 18:00",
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
            notificationService: notificationService,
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
                minutesUntilStart: nil,
                isCourse: true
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
                minutesUntilStart: 25,
                isCourse: true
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
                minutesUntilStart: 185,
                isCourse: true
            ),
            WidgetCourseItem(
                id: "event_\(evTeam.id.uuidString)",
                title: "软件工程课程设计组会",
                location: "创新工场 402",
                teacher: nil,
                startTime: "19:00",
                endTime: "20:30",
                startSection: 9,
                endSection: 10,
                colorHex: evTeam.color,
                isOngoing: false,
                minutesUntilStart: 485,
                isCourse: false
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
                    minutesUntilStart: nil,
                    isCourse: item.sourceType == .course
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
            lastUpdated: SharedFormatters.iso8601String(from: now)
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

        return ShowcaseDemoEnvironment(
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
}
