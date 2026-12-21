import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

@Suite("WidgetExtensionTests")
struct WidgetExtensionTests {
    @Test
    func widgetDataStoreRoundTripIsIsolatedToCustomURL() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClassFlowWidgetTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let customURL = root.appendingPathComponent("widget_data.json")
        let store = WidgetDataStore(customURL: customURL)
        var expected = ClassFlowTimelineProvider.makePreviewPayload()
        expected.weekDisplayMode = "focusedGrid"
        expected.weekTimeRangeMode = "fullDay"
        expected.extraLargeDisplayMode = "coursesOnly"
        expected.extraLargeTimeRangeMode = "auto"
        try store.save(expected)
        let attrs = try FileManager.default.attributesOfItem(atPath: customURL.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)

        let loaded = store.load()
        #expect(loaded.semesterName == expected.semesterName)
        #expect(loaded.currentWeek == expected.currentWeek)
        #expect(loaded.todayDateString == expected.todayDateString)
        #expect(loaded.nextClass == expected.nextClass)
        #expect(loaded.todayClasses == expected.todayClasses)
        #expect(loaded.weekSchedule == expected.weekSchedule)
        #expect(loaded.weekDisplayMode == "focusedGrid")
        #expect(loaded.weekTimeRangeMode == "fullDay")
        #expect(loaded.extraLargeDisplayMode == "coursesOnly")
        #expect(loaded.extraLargeTimeRangeMode == "auto")
    }

    @Test
    func widgetDataStoreCandidatesExcludeTmpAndDeduplicateContainer() {
        let home = URL(fileURLWithPath: "/Users/classflow-test", isDirectory: true)
        let appSupportFile = home.appendingPathComponent("Library/Application Support/ClassFlow/widget_data.json")
        let containerFile = home.appendingPathComponent(
            "Library/Containers/org.classflow.ClassFlow.ClassFlowWidgets/Data/Library/Application Support/ClassFlow/widget_data.json"
        )
        let appURLs = WidgetDataStore.resolvedCandidateURLs(
            fileURL: appSupportFile,
            isCustomURL: false,
            homeDirectory: home
        )
        #expect(appURLs.count == 2)
        #expect(appURLs.allSatisfy { !$0.path.hasPrefix("/tmp/") && !$0.path.contains("classflow_widget_data") })
        let containerURLs = WidgetDataStore.resolvedCandidateURLs(
            fileURL: containerFile,
            isCustomURL: false,
            homeDirectory: home
        )
        #expect(containerURLs.count == 1)
        #expect(containerURLs.first?.standardizedFileURL == containerFile.standardizedFileURL)
    }

    @Test("Widget payload builder uses the injected date for week calculation")
    @MainActor
    func makeWidgetTimelinePayloadUsesInjectedNowForWeek() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClassFlowWidgetNowTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let database = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
        let semester = Semester(
            name: "测试学期",
            startDate: "2026-09-01",
            endDate: "2027-02-28",
            totalWeeks: 25,
            isCurrent: true
        )
        try database.save(LocalDatabase.DatabasePayload(semesters: [semester]))
        let state = AppState(
            database: database,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )
        let fixedDate = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 8, hour: 9, minute: 0)))
        let payload = try #require(state.makeWidgetTimelinePayload(now: fixedDate))
        #expect(payload.todayDateString == "2026-09-08")
        #expect(payload.currentWeek == state.calculatedCurrentWeek(at: fixedDate))
        #expect(payload.currentWeek == 2)
        #expect(payload.weekSchedule.contains(where: { $0.dateString == payload.todayDateString }))
    }

    @Test
    func largeAndExtraLargeWidgetDisplayModesAreIndependent() throws {
        // Legacy payloads without XL-specific keys inherit the old shared setting for both sizes.
        let legacyJSON = #"{"semesterName":"2026秋","currentWeek":16,"todayDateString":"2026-12-21","weekDisplayMode":"focusedGrid","weekTimeRangeMode":"fullDay"}"#.data(using: .utf8)!
        let legacy = try JSONDecoder().decode(WidgetTimelinePayload.self, from: legacyJSON)
        #expect(legacy.resolvedDisplayMode(forExtraLarge: false) == "focusedGrid")
        #expect(legacy.resolvedDisplayMode(forExtraLarge: true) == "focusedGrid")
        #expect(legacy.resolvedTimeRangeMode(forExtraLarge: false) == "fullDay")
        #expect(legacy.resolvedTimeRangeMode(forExtraLarge: true) == "fullDay")

        // New payloads carry separate Large and ExtraLarge settings.
        let custom = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 16,
            todayDateString: "2026-12-21",
            weekDisplayMode: "smart",
            weekTimeRangeMode: "auto",
            extraLargeDisplayMode: "focusedGrid",
            extraLargeTimeRangeMode: "fullDay"
        )
        #expect(custom.resolvedDisplayMode(forExtraLarge: false) == "smart")
        #expect(custom.resolvedTimeRangeMode(forExtraLarge: false) == "auto")
        #expect(custom.resolvedDisplayMode(forExtraLarge: true) == "focusedGrid")
        #expect(custom.resolvedTimeRangeMode(forExtraLarge: true) == "fullDay")
        let roundTripped = try JSONDecoder().decode(WidgetTimelinePayload.self, from: JSONEncoder().encode(custom))
        #expect(roundTripped == custom)

        // Legacy AppSettings inherit the old shared widget mode for XL; new settings keep both.
        let legacySettingsJSON = #"{"widgetWeekDisplayMode":"focusedGrid","widgetWeekTimeRangeMode":"fullDay"}"#.data(using: .utf8)!
        let legacySettings = try JSONDecoder().decode(AppSettings.self, from: legacySettingsJSON)
        #expect(legacySettings.widgetWeekDisplayMode == "focusedGrid")
        #expect(legacySettings.widgetExtraLargeDisplayMode == "focusedGrid")
        #expect(legacySettings.widgetExtraLargeTimeRangeMode == "fullDay")

        var independent = AppSettings()
        independent.widgetWeekDisplayMode = "coursesOnly"
        independent.widgetWeekTimeRangeMode = "auto"
        independent.widgetExtraLargeDisplayMode = "focusedGrid"
        independent.widgetExtraLargeTimeRangeMode = "fullDay"
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(independent))
        #expect(decoded.widgetWeekDisplayMode == "coursesOnly")
        #expect(decoded.widgetWeekTimeRangeMode == "auto")
        #expect(decoded.widgetExtraLargeDisplayMode == "focusedGrid")
        #expect(decoded.widgetExtraLargeTimeRangeMode == "fullDay")
    }

    @Test("Widget settings preview uses live schedule instead of a stale stored snapshot")
    @MainActor
    func widgetSettingsPreviewPrefersLiveScheduleOverStaleStoredSnapshot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClassFlowWidgetPreviewTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let database = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
        let widgetStore = WidgetDataStore(customURL: root.appendingPathComponent("widget_data.json"))
        let semester = Semester(
            name: "真实学期",
            startDate: "2026-09-01",
            endDate: "2027-01-24",
            totalWeeks: 25,
            isCurrent: true
        )
        let courseId = UUID()
        let course = Course(
            id: courseId,
            semesterId: semester.id,
            name: "真实课程",
            teacher: "王老师",
            color: "#5B7FB5",
            schedules: [
                CourseSchedule(
                    id: UUID(),
                    courseId: courseId,
                    dayOfWeek: 1,
                    startSection: 1,
                    endSection: 2,
                    classroom: "A101",
                    weekPattern: .all
                )
            ]
        )
        try database.save(LocalDatabase.DatabasePayload(semesters: [semester], courses: [course]))
        let state = AppState(
            database: database,
            notificationService: MockNotificationService(),
            widgetDataStore: widgetStore
        )
        state.settings.widgetWeekDisplayMode = "focusedGrid"
        state.settings.widgetWeekTimeRangeMode = "fullDay"
        state.settings.widgetExtraLargeDisplayMode = "coursesOnly"
        state.settings.widgetExtraLargeTimeRangeMode = "auto"

        // Simulate a stale sample/demo snapshot on disk while the app already holds real data.
        try widgetStore.save(ClassFlowTimelineProvider.makePreviewPayload())

        let preview = WidgetSettingsTab(appState: state).buildResolvedPayload()
        #expect(preview.semesterName == "真实学期")
        #expect(preview.semesterName != ClassFlowTimelineProvider.makePreviewPayload().semesterName)
        #expect(!preview.weekSchedule.flatMap(\.courses).contains(where: { $0.title == "高等数学" }))
        #expect(preview.weekDisplayMode == "focusedGrid")
        #expect(preview.weekTimeRangeMode == "fullDay")
        #expect(preview.extraLargeDisplayMode == "coursesOnly")
        #expect(preview.extraLargeTimeRangeMode == "auto")
    }

    @Test
    func timelineProviderPreviewPayloadPopulated() {
        let preview = ClassFlowTimelineProvider.makePreviewPayload()
        #expect(!preview.todayDateString.isEmpty)
        #expect(preview.nextClass != nil)
        #expect(!preview.todayClasses.isEmpty)
        #expect(!preview.weekSchedule.isEmpty)

        let empty = ClassFlowTimelineProvider.makeEmptyPayload()
        #expect(empty.todayDateString.isEmpty)
        #expect(empty.nextClass == nil)
        #expect(empty.todayClasses.isEmpty)
        #expect(empty.weekSchedule.isEmpty)
    }

    @Test
    func legacyPayloadAndSettingsNormalizationDefaultsToSmart() throws {
        let legacyJSON = """
        {
          "semesterName": "大四上学期",
          "currentWeek": 15,
          "todayDateString": "2026-12-13",
          "todayClasses": [],
          "weekDisplayMode": "all",
          "weekSchedule": [
            {
              "id": 1,
              "dayName": "周一",
              "dateString": "2026-12-07",
              "courses": [
                {
                  "id": "course_occ_58C",
                  "title": "程序分析与安全",
                  "location": "A415",
                  "startTime": "14:30",
                  "endTime": "16:05",
                  "startSection": 5,
                  "endSection": 6,
                  "colorHex": "#E05A47"
                },
                {
                  "id": "event_occ_5528",
                  "title": "起床与早餐",
                  "startTime": "08:00",
                  "endTime": "08:45",
                  "startSection": 1,
                  "endSection": 1,
                  "colorHex": "#999999"
                }
              ]
            }
          ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(WidgetTimelinePayload.self, from: legacyJSON)
        #expect(decoded.weekDisplayMode == "smart")
        #expect(decoded.weekTimeRangeMode == "auto")
        #expect(decoded.weekSchedule.count == 1)
        #expect(decoded.weekSchedule[0].courses.count == 2)
        #expect(decoded.weekSchedule[0].courses[0].isCourse == true)
        #expect(decoded.weekSchedule[0].courses[1].isCourse == false)

        #expect(WidgetTimelinePayload.normalizedWeekDisplayMode("all") == "smart")
        #expect(WidgetTimelinePayload.normalizedWeekDisplayMode("smart") == "smart")
        #expect(WidgetTimelinePayload.normalizedWeekDisplayMode("coursesOnly") == "coursesOnly")
        #expect(WidgetTimelinePayload.normalizedWeekDisplayMode("focusedGrid") == "focusedGrid")

        let settingsJSON = #"{"widgetWeekDisplayMode":"all"}"#.data(using: .utf8)!
        let decodedSettings = try JSONDecoder().decode(AppSettings.self, from: settingsJSON)
        #expect(decodedSettings.widgetWeekDisplayMode == "smart")
    }

    @Test
    func filteredDaysFiltersCoursesAndSortsChronologically() {
        let lateEvent = WidgetCourseItem(
            id: "event_late", title: "睡觉", location: nil, teacher: nil,
            startTime: "23:20", endTime: "23:30", startSection: 14, endSection: 14,
            colorHex: "#8E8E93", isCourse: false
        )
        let earlyEvent = WidgetCourseItem(
            id: "event_early", title: "起床与早餐", location: nil, teacher: nil,
            startTime: "08:00", endTime: "08:45", startSection: 1, endSection: 1,
            colorHex: "#8E8E93", isCourse: false
        )
        let eveningEvent = WidgetCourseItem(
            id: "event_sport", title: "运动", location: nil, teacher: nil,
            startTime: "20:50", endTime: "21:50", startSection: 11, endSection: 13,
            colorHex: "#A5998C", isCourse: false
        )
        let course = WidgetCourseItem(
            id: "course_sec", title: "程序分析与安全", location: "A415", teacher: nil,
            startTime: "14:30", endTime: "16:05", startSection: 5, endSection: 6,
            colorHex: "#D96B5E", isCourse: true
        )

        var payload = WidgetTimelinePayload(
            semesterName: "大四上学期",
            currentWeek: 15,
            todayDateString: "2026-12-07",
            weekSchedule: [
                WidgetDaySchedule(
                    id: 1, dayName: "周一", dateString: "2026-12-07",
                    courses: [course, lateEvent, eveningEvent, earlyEvent]
                )
            ],
            weekDisplayMode: "coursesOnly",
            weekTimeRangeMode: "auto"
        )

        let coursesOnlyDays = WidgetWeekLayoutEngine.filteredDays(from: payload)
        #expect(coursesOnlyDays[0].courses.map(\.id) == ["course_sec"])

        payload.weekDisplayMode = "focusedGrid"
        let allDays = WidgetWeekLayoutEngine.filteredDays(from: payload)
        #expect(allDays[0].courses.map(\.id) == ["event_early", "course_sec", "event_sport", "event_late"])
    }

    @Test
    func focusedWindowAndZeroOverlapNextLaneCeilingWorkCorrectly() {
        let morning = WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: 9 * 60 + 30)
        #expect(morning.startMinute == 8 * 60)
        #expect(morning.endMinute == 16 * 60)
        #expect(morning.windowLabel == "上午–午后")

        let afternoon = WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: 15 * 60)
        #expect(afternoon.startMinute == 12 * 60)
        #expect(afternoon.endMinute == 20 * 60)
        #expect(afternoon.windowLabel == "午后–傍晚")

        let evening = WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: 20 * 60 + 15)
        #expect(evening.startMinute == 16 * 60)
        #expect(evening.endMinute == 24 * 60)
        #expect(evening.windowLabel == "傍晚–夜间")

        let earlyMorning = WidgetCourseItem(
            id: "e_morning", title: "早起", location: nil, teacher: nil,
            startTime: "08:00", endTime: "08:45", startSection: 1, endSection: 1,
            colorHex: "#8E8E93", isCourse: false
        )
        let review = WidgetCourseItem(
            id: "e_review", title: "每日复盘", location: nil, teacher: nil,
            startTime: "20:30", endTime: "20:50", startSection: 11, endSection: 11,
            colorHex: "#D96B5E", isCourse: false
        )
        let sport = WidgetCourseItem(
            id: "e_sport", title: "运动", location: nil, teacher: nil,
            startTime: "20:50", endTime: "21:50", startSection: 11, endSection: 13,
            colorHex: "#A5998C", isCourse: false
        )

        let blocks = WidgetWeekLayoutEngine.layoutBlocks(
            for: [earlyMorning, review, sport],
            range: evening,
            filterToRange: true
        )
        // 08:00-08:45 is completely outside 16:00-24:00 focused window
        #expect(blocks.map(\.id) == ["e_review", "e_sport"])

        let reviewBlock = blocks.first { $0.id == "e_review" }
        let sportBlock = blocks.first { $0.id == "e_sport" }
        #expect(reviewBlock?.nextSameLaneStartFraction == sportBlock?.startFraction)
        #expect(sportBlock?.nextSameLaneStartFraction == nil)
    }

    @Test
    func timeRangeAndOverlapLaneLayoutStayBounded() {
        let course = WidgetCourseItem(
            id: "course_sec", title: "程序分析与安全", location: "A415", teacher: nil,
            startTime: "14:30", endTime: "16:05", startSection: 5, endSection: 6,
            colorHex: "#D96B5E", isCourse: true
        )
        let overlappingEvent = WidgetCourseItem(
            id: "event_tech", title: "技术学习与实践", location: nil, teacher: nil,
            startTime: "13:00", endTime: "15:00", startSection: 5, endSection: 5,
            colorHex: "#A5998C", isCourse: false
        )
        let eveningCourse1 = WidgetCourseItem(
            id: "course_eve1", title: "认证与访问控制", location: "A415", teacher: nil,
            startTime: "18:30", endTime: "20:05", startSection: 9, endSection: 10,
            colorHex: "#55949A", isCourse: true
        )
        let eveningCourse2 = WidgetCourseItem(
            id: "course_eve2", title: "网络安全实验", location: "B202", teacher: nil,
            startTime: "19:00", endTime: "20:30", startSection: 9, endSection: 11,
            colorHex: "#5B6AD0", isCourse: true
        )
        let noonEvent1 = WidgetCourseItem(
            id: "event_noon1", title: "午餐", location: nil, teacher: nil,
            startTime: "11:30", endTime: "12:30", startSection: 4, endSection: 4,
            colorHex: "#A5998C", isCourse: false
        )
        let noonEvent2 = WidgetCourseItem(
            id: "event_noon2", title: "社团例会", location: nil, teacher: nil,
            startTime: "12:00", endTime: "12:45", startSection: 4, endSection: 4,
            colorHex: "#2F9E66", isCourse: false
        )

        let day = WidgetDaySchedule(
            id: 1, dayName: "周一", dateString: "2026-12-07",
            courses: [course, overlappingEvent, eveningCourse1, eveningCourse2, noonEvent1, noonEvent2]
        )

        let autoRange = WidgetWeekLayoutEngine.computeTimeRange(days: [day], mode: "auto")
        #expect(autoRange.startMinute == 8 * 60)
        #expect(autoRange.endMinute == 22 * 60)
        #expect(autoRange.hourTicks == [8, 10, 12, 14, 16, 18, 20, 22])

        let fullRange = WidgetWeekLayoutEngine.computeTimeRange(days: [day], mode: "fullDay")
        #expect(fullRange.startMinute == 8 * 60)
        #expect(fullRange.endMinute == 24 * 60)
        #expect(fullRange.hourTicks == [8, 10, 12, 14, 16, 18, 20, 22, 24])

        let blocks = WidgetWeekLayoutEngine.layoutBlocks(for: day.courses, range: autoRange)
        // overlappingEvent must be suppressed by course_sec across all widths
        #expect(!blocks.contains { $0.id == "event_tech" })
        #expect(blocks.count == 5)

        let afternoonBlock = blocks.first { $0.id == "course_sec" }
        #expect(afternoonBlock?.laneCount == 1)
        #expect(afternoonBlock?.laneIndex == 0)

        let overlapCourseBlocks = blocks.filter { $0.id == "course_eve1" || $0.id == "course_eve2" }
        #expect(overlapCourseBlocks.count == 2)
        #expect(overlapCourseBlocks.allSatisfy { $0.laneCount == 2 })
        #expect(Set(overlapCourseBlocks.map(\.laneIndex)) == Set([0, 1]))

        let overlapEventBlocks = blocks.filter { $0.id == "event_noon1" || $0.id == "event_noon2" }
        #expect(overlapEventBlocks.count == 2)
        #expect(overlapEventBlocks.allSatisfy { $0.laneCount == 2 })
        #expect(Set(overlapEventBlocks.map(\.laneIndex)) == Set([0, 1]))

        for block in blocks {
            #expect(block.startFraction >= 0.0)
            #expect(block.endFraction <= 1.0)
            #expect(block.endFraction > block.startFraction)
        }
    }

    @Test
    func todayTimelineSuppressesEventsOverlappingCourses() {
        let cal = Calendar.current
        let baseDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 14, minute: 40))!
        let activeCourse = WidgetCourseItem(
            id: "course_now", title: "程序分析与安全", location: "A415", teacher: nil,
            startTime: "14:30", endTime: "16:05", startSection: 5, endSection: 6,
            colorHex: "#D96B5E", isOngoing: false, isCourse: true
        )
        let conflictingEvent = WidgetCourseItem(
            id: "event_conflict", title: "科研深度工作 B", location: nil, teacher: nil,
            startTime: "15:30", endTime: "17:30", startSection: 6, endSection: 8,
            colorHex: "#A5998C", isOngoing: false, isCourse: false
        )
        let clearEveningEvent = WidgetCourseItem(
            id: "event_dinner", title: "晚餐", location: nil, teacher: nil,
            startTime: "17:30", endTime: "18:00", startSection: 8, endSection: 8,
            colorHex: "#D96B5E", isOngoing: false, isCourse: false
        )

        let payload = WidgetTimelinePayload(
            semesterName: "大四上学期",
            currentWeek: 15,
            todayDateString: "2026-12-13",
            todayClasses: [conflictingEvent, activeCourse, clearEveningEvent]
        )

        let recomputed = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: baseDate)
        #expect(recomputed.todayClasses.map(\.id) == ["course_now", "event_dinner"])
        #expect(recomputed.nextClass?.id == "course_now")

        let prioritized = WidgetWeekLayoutEngine.prioritizeTodayItems(recomputed.todayClasses, limit: 3)
        #expect(prioritized.visible.map(\.id) == ["course_now", "event_dinner"])
    }

    @Test
    func recomputeLivePayloadAndTransitionDatesAdvanceSchedule() {
        let cal = Calendar.current
        let baseDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 14, minute: 0))!

        let pastItem = WidgetCourseItem(
            id: "c_past", title: "早课", location: "A101", teacher: nil,
            startTime: "09:00", endTime: "10:35", startSection: 1, endSection: 2,
            colorHex: "#5B6AD0", isOngoing: true, isCourse: true
        )
        let currentItem = WidgetCourseItem(
            id: "c_now", title: "科研深度工作", location: nil, teacher: nil,
            startTime: "13:30", endTime: "15:00", startSection: 5, endSection: 6,
            colorHex: "#A5998C", isOngoing: false, isCourse: false
        )
        let upcomingItem = WidgetCourseItem(
            id: "c_next", title: "程序分析与安全", location: "A415", teacher: nil,
            startTime: "16:15", endTime: "17:50", startSection: 7, endSection: 8,
            colorHex: "#D96B5E", isOngoing: false, isCourse: true
        )

        let payload = WidgetTimelinePayload(
            semesterName: "大四上学期",
            currentWeek: 15,
            todayDateString: "2026-12-13",
            nextClass: pastItem,
            todayClasses: [upcomingItem, pastItem, currentItem]
        )

        let recomputed = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: baseDate)
        #expect(recomputed.todayClasses.map(\.id) == ["c_past", "c_now", "c_next"])
        #expect(recomputed.todayClasses[0].isOngoing == false)
        #expect(recomputed.todayClasses[1].isOngoing == true)
        #expect(recomputed.todayClasses[2].minutesUntilStart == 135)
        #expect(recomputed.nextClass?.id == "c_now")

        let transitions = WidgetWeekLayoutEngine.upcomingTransitionDates(for: payload, from: baseDate, maxCount: 6)
        #expect(transitions.count == 5) // baseDate + 15:00 + 16:15 + 17:50 + midnight (00:00)
        #expect(transitions.first == baseDate)
    }

    @Test
    func prioritizeTodayItemsSkipsFinishedMorningRoutines() {
        let finished1 = WidgetCourseItem(
            id: "e1", title: "早餐", location: nil, teacher: nil,
            startTime: "08:00", endTime: "08:45", startSection: 1, endSection: 1,
            colorHex: "#999999", isOngoing: false, minutesUntilStart: nil, isCourse: false
        )
        let finished2 = WidgetCourseItem(
            id: "e2", title: "科研", location: nil, teacher: nil,
            startTime: "09:00", endTime: "11:30", startSection: 1, endSection: 4,
            colorHex: "#999999", isOngoing: false, minutesUntilStart: nil, isCourse: false
        )
        let ongoing = WidgetCourseItem(
            id: "c1", title: "程序分析与安全", location: "A415", teacher: nil,
            startTime: "14:30", endTime: "16:05", startSection: 5, endSection: 6,
            colorHex: "#D96B5E", isOngoing: true, minutesUntilStart: nil, isCourse: true
        )
        let upcoming1 = WidgetCourseItem(
            id: "e3", title: "晚餐", location: nil, teacher: nil,
            startTime: "17:30", endTime: "18:00", startSection: 8, endSection: 8,
            colorHex: "#999999", isOngoing: false, minutesUntilStart: 120, isCourse: false
        )
        let upcoming2 = WidgetCourseItem(
            id: "e4", title: "英语学习", location: nil, teacher: nil,
            startTime: "18:00", endTime: "19:00", startSection: 9, endSection: 9,
            colorHex: "#999999", isOngoing: false, minutesUntilStart: 150, isCourse: false
        )
        let upcoming3 = WidgetCourseItem(
            id: "e5", title: "复盘", location: nil, teacher: nil,
            startTime: "20:30", endTime: "20:50", startSection: 11, endSection: 11,
            colorHex: "#999999", isOngoing: false, minutesUntilStart: 300, isCourse: false
        )

        let result = WidgetWeekLayoutEngine.prioritizeTodayItems(
            [upcoming2, finished1, ongoing, upcoming3, finished2, upcoming1],
            limit: 3
        )
        #expect(result.visible.map(\.id) == ["c1", "e3", "e4"])
        #expect(result.remainingCount == 1)
    }

    @Test
    func compactGridTitleStripsLeadingEmojiOnlyInNarrowMode() {
        #expect(WidgetWeekLayoutEngine.compactGridTitle("🌅 起床与早餐", stripLeadingEmoji: true) == "起床与早餐")
        #expect(WidgetWeekLayoutEngine.compactGridTitle("🔬 科研深度工作 A", stripLeadingEmoji: true) == "科研深度工作 A")
        #expect(WidgetWeekLayoutEngine.compactGridTitle("100分课程", stripLeadingEmoji: true) == "100分课程")
        #expect(WidgetWeekLayoutEngine.compactGridTitle("🌅✨", stripLeadingEmoji: true) == "🌅✨")
        #expect(WidgetWeekLayoutEngine.compactGridTitle("🌅 起床与早餐", stripLeadingEmoji: false) == "🌅 起床与早餐")
    }

    @Test
    func narrowColumnsSuppressOverlappingEventsToProtectCourses() {
        let course = WidgetCourseItem(
            id: "course_sec", title: "程序分析与安全", location: "A415", teacher: nil,
            startTime: "10:15", endTime: "11:50", startSection: 3, endSection: 4,
            colorHex: "#D96B5E", isCourse: true
        )
        let overlappingEvent = WidgetCourseItem(
            id: "event_research", title: "科研深度工作 A", location: nil, teacher: nil,
            startTime: "09:00", endTime: "11:30", startSection: 1, endSection: 4,
            colorHex: "#A5998C", isCourse: false
        )
        let afternoonEvent = WidgetCourseItem(
            id: "event_tech", title: "技术学习与实践", location: nil, teacher: nil,
            startTime: "13:00", endTime: "15:00", startSection: 5, endSection: 5,
            colorHex: "#A5998C", isCourse: false
        )

        let range = WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: 10 * 60)
        let blocks = WidgetWeekLayoutEngine.layoutBlocks(
            for: [course, overlappingEvent, afternoonEvent],
            range: range,
            filterToRange: true,
            suppressOverlappingEventsInNarrowColumns: true
        )

        #expect(blocks.map(\.id) == ["course_sec", "event_tech"])
        let courseBlock = blocks.first { $0.id == "course_sec" }
        #expect(courseBlock?.laneCount == 1)
        #expect(courseBlock?.laneIndex == 0)
    }

    @Test
    func appearanceTokensBackwardsCompatibleDefaultsAndRoundTrip() throws {
        let legacyJSON = #"{"semesterName":"2026秋","currentWeek":3,"todayDateString":"2026-09-14"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(WidgetTimelinePayload.self, from: legacyJSON)
        #expect(decoded.headerColorHex == "#1F1F1F")
        #expect(decoded.cardOpacity == 0.88)
        #expect(decoded.cardCornerRadius == 6.0)
        #expect(decoded.showAtPrefixForRoom == true)

        let custom = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 3,
            todayDateString: "2026-09-14",
            headerColorHex: "#3A6EA5",
            cardOpacity: 0.78,
            cardCornerRadius: 10.0,
            showAtPrefixForRoom: false
        )
        let encoded = try JSONEncoder().encode(custom)
        let roundTripped = try JSONDecoder().decode(WidgetTimelinePayload.self, from: encoded)
        #expect(roundTripped.headerColorHex == "#3A6EA5")
        #expect(roundTripped.cardOpacity == 0.78)
        #expect(roundTripped.cardCornerRadius == 10.0)
        #expect(roundTripped.showAtPrefixForRoom == false)
    }

    @Test
    func macOSPackagingScriptUsesNSExtensionMainEntryPoint() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // macos
            .deletingLastPathComponent() // apps
            .deletingLastPathComponent() // repo root
        let scriptURL = repoRoot.appendingPathComponent("scripts/package_macos.sh")
        let content = try String(contentsOf: scriptURL, encoding: .utf8)

        #expect(content.contains("-application-extension"))
        #expect(content.contains("-Xlinker -e -Xlinker _NSExtensionMain"))
        // Build 50 split the single-source widget module; packaging must not reference the deleted file.
        #expect(!content.contains("ClassFlowWidgetData.swift"))
        for widgetSource in [
            "WidgetModels.swift",
            "WidgetDataStore.swift",
            "WidgetWeekLayoutEngine.swift",
            "WidgetWeekGridView.swift",
            "WidgetSharedComponents.swift",
            "NextAndTodayWidgetViews.swift",
            "WeekOverviewWidgetView.swift",
            "ClassFlowWidgetExtension.swift"
        ] {
            #expect(content.contains(widgetSource))
        }
    }

    @Test
    func recomputeLivePayloadHandlesMidWeekAndSundayToMondayRollover() throws {
        let cal = Calendar.current

        let sunItem = WidgetCourseItem(
            id: "course_sun", title: "周日研讨", location: "B201", teacher: nil,
            startTime: "10:00", endTime: "11:30", startSection: 3, endSection: 4, colorHex: "#5B7FB5"
        )
        let wedItem = WidgetCourseItem(
            id: "course_wed", title: "周三操作系统", location: "A415", teacher: nil,
            startTime: "14:00", endTime: "15:35", startSection: 5, endSection: 6, colorHex: "#56A3A6"
        )
        let nextMonItem = WidgetCourseItem(
            id: "course_mon", title: "周一机器学习", location: "C102", teacher: nil,
            startTime: "08:30", endTime: "10:05", startSection: 1, endSection: 2, colorHex: "#E05A47"
        )

        let week15 = [
            WidgetDaySchedule(id: 3, dayName: "周三", dateString: "2026-12-09", courses: [wedItem]),
            WidgetDaySchedule(id: 7, dayName: "周日", dateString: "2026-12-13", courses: [sunItem])
        ]
        let week16 = [
            WidgetDaySchedule(id: 1, dayName: "周一", dateString: "2026-12-14", courses: [nextMonItem])
        ]

        let payload = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 15,
            todayDateString: "2026-12-09",
            nextClass: wedItem,
            todayClasses: [wedItem],
            weekSchedule: week15,
            nextWeekNumber: 16,
            nextWeekSchedule: week16
        )

        // 1. Mid-week rollover (Wed 12-09 -> Sun 12-13 09:30 within current weekSchedule)
        let sunMorning = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 9, minute: 30)))
        let midWeek = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: sunMorning)
        #expect(midWeek.currentWeek == 15)
        #expect(midWeek.todayDateString == "2026-12-13")
        #expect(midWeek.todayClasses.map(\.id) == ["course_sun"])
        #expect(midWeek.nextClass?.id == "course_sun")
        #expect(midWeek.nextClass?.minutesUntilStart == 30)

        // 2. Sunday -> Monday rollover (12-13 -> 12-14 08:00 promotes nextWeekSchedule & nextWeekNumber)
        let monMorning = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8, minute: 0)))
        let rolledOver = WidgetWeekLayoutEngine.recomputeLivePayload(midWeek, at: monMorning)
        #expect(rolledOver.currentWeek == 16)
        #expect(rolledOver.todayDateString == "2026-12-14")
        #expect(rolledOver.weekSchedule == week16)
        #expect(rolledOver.todayClasses.map(\.id) == ["course_mon"])
        #expect(rolledOver.nextClass?.id == "course_mon")
        #expect(rolledOver.nextClass?.minutesUntilStart == 30)

        // 3. Stale >14 day gap clears stale classes
        let farFuture = try #require(cal.date(from: DateComponents(year: 2027, month: 1, day: 10, hour: 9, minute: 0)))
        let staleCleared = WidgetWeekLayoutEngine.recomputeLivePayload(rolledOver, at: farFuture)
        #expect(staleCleared.todayDateString == "2027-01-10")
        #expect(staleCleared.todayClasses.isEmpty)
        #expect(staleCleared.nextClass == nil)
        #expect(staleCleared.weekSchedule.isEmpty)
        #expect(staleCleared.nextWeekSchedule == nil)
        #expect(staleCleared.nextWeekNumber == nil)

        // 4. upcomingTransitionDates always includes midnight (next day 00:00)
        let localCal = Calendar.current
        let lateEvening = try #require(localCal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 23, minute: 15)))
        let transitions = WidgetWeekLayoutEngine.upcomingTransitionDates(for: midWeek, from: lateEvening)
        let expectedMidnight = localCal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 0, minute: 0))
        #expect(transitions.contains(expectedMidnight!))
    }

    // MARK: - Build 50: height-aware grid card typography

    @Test
    func gridCardTypographyUsesAvailableHeightInsteadOfFixedTwoLines() {
        // Tall proportional cards must grow beyond the historical 2-line cap.
        let tall = WidgetWeekLayoutEngine.gridCardTypography(
            height: 64, width: 60, isDenseWidth: false,
            isCourse: true, hasFooter: true, laneCount: 1
        )
        #expect(tall.showsTitle)
        #expect(tall.titleLineLimit >= 4)
        #expect(tall.showFooter)
        #expect(tall.titleFontSize == 9.5)
        #expect(tall.footerFontSize == 7.5)
        #expect(tall.minimumScaleFactor == 0.85)

        // 44pt used to be the 2-line threshold; it must still fit a footer and two title lines.
        let mid = WidgetWeekLayoutEngine.gridCardTypography(
            height: 44, width: 60, isDenseWidth: false,
            isCourse: true, hasFooter: true, laneCount: 1
        )
        #expect(mid.titleLineLimit == 2)

        // The regression that clipped 20-29pt cards to one line is now covered here.
        let compact = WidgetWeekLayoutEngine.gridCardTypography(
            height: 24, width: 40, isDenseWidth: false,
            isCourse: true, hasFooter: true, laneCount: 1
        )
        #expect(compact.titleLineLimit == 2)
        #expect(!compact.showFooter)
        #expect(compact.minimumScaleFactor == 0.84)

        let denseTall = WidgetWeekLayoutEngine.gridCardTypography(
            height: 64, width: 24, isDenseWidth: true,
            isCourse: true, hasFooter: true, laneCount: 1
        )
        #expect(denseTall.titleLineLimit >= 4)
        #expect(denseTall.titleFontSize == 9.0)
        #expect(denseTall.footerFontSize == 7.0)

        // 70pt+ cards step up the font again instead of only adding more tiny lines.
        let veryTall = WidgetWeekLayoutEngine.gridCardTypography(
            height: 80, width: 60, isDenseWidth: false,
            isCourse: true, hasFooter: true, laneCount: 1
        )
        #expect(veryTall.titleLineLimit >= 5)
        #expect(veryTall.titleFontSize == 10.5)
        #expect(veryTall.footerFontSize == 7.5)
    }

    @Test
    func gridCardTypographyKeepsHairlineLaneBlocksReadable() {
        // Single-lane slivers still show one scaled-down title line.
        let singleLaneSliver = WidgetWeekLayoutEngine.gridCardTypography(
            height: 8, width: 30, isDenseWidth: false,
            isCourse: true, hasFooter: true, laneCount: 1
        )
        #expect(singleLaneSliver.showsTitle)
        #expect(singleLaneSliver.titleLineLimit == 1)
        #expect(!singleLaneSliver.showFooter)

        // Competing lanes at 8pt are too narrow even for one readable line.
        let competingLaneSliver = WidgetWeekLayoutEngine.gridCardTypography(
            height: 8, width: 12, isDenseWidth: true,
            isCourse: true, hasFooter: true, laneCount: 2
        )
        #expect(!competingLaneSliver.showsTitle)

        let shortCard = WidgetWeekLayoutEngine.gridCardTypography(
            height: 15, width: 30, isDenseWidth: false,
            isCourse: false, hasFooter: true, laneCount: 2
        )
        #expect(shortCard.showsTitle)
        #expect(shortCard.titleLineLimit == 1)
        #expect(!shortCard.showFooter)
    }

    @Test
    func gridCardTypographyLineBudgetIsMonotonicWithHeight() {
        var previousLineLimit = 0
        for height in stride(from: 10, through: 96, by: 2) {
            let typo = WidgetWeekLayoutEngine.gridCardTypography(
                height: CGFloat(height), width: 48, isDenseWidth: false,
                isCourse: true, hasFooter: false, laneCount: 1
            )
            #expect(typo.showsTitle)
            #expect(typo.titleLineLimit >= previousLineLimit)
            previousLineLimit = max(previousLineLimit, typo.titleLineLimit)
        }
        // 96pt cards must expose a generous multi-line budget instead of the old 2-line ceiling.
        #expect(previousLineLimit >= 7)
    }

    @Test
    func gridCardTypographyYieldsFooterWhenItUnlocksFullTitle() {
        // Wide-but-short card: one line + footer would ellipsize the 10-character title,
        // while dropping the footer lets all characters wrap into three lines.
        let adapted = WidgetWeekLayoutEngine.gridCardTypography(
            height: 33, width: 50, isDenseWidth: true,
            isCourse: true, hasFooter: true, laneCount: 1,
            title: "计算机图形学与着色器", leadingPadding: 3, trailingPadding: 2.5
        )
        #expect(!adapted.showFooter)
        #expect(adapted.titleLineLimit == 2)

        // A six-character title already fits the scaled one-line budget, so metadata stays.
        let keepsFooter = WidgetWeekLayoutEngine.gridCardTypography(
            height: 33, width: 50, isDenseWidth: true,
            isCourse: true, hasFooter: true, laneCount: 1,
            title: "人工智能安全", leadingPadding: 3, trailingPadding: 2.5
        )
        #expect(keepsFooter.showFooter)
        #expect(keepsFooter.titleLineLimit == 1)

        // Even when the full title still cannot fit, extra title lines beat a footer
        // inside an extremely narrow split lane.
        let narrowLane = WidgetWeekLayoutEngine.gridCardTypography(
            height: 33, width: 33, isDenseWidth: true,
            isCourse: true, hasFooter: true, laneCount: 2,
            title: "分布式数据库系统", leadingPadding: 3, trailingPadding: 2.5
        )
        #expect(!narrowLane.showFooter)
        #expect(narrowLane.titleLineLimit > 1)

        let smartCard = WidgetWeekLayoutEngine.gridCardTypography(
            height: 31, width: 43, isDenseWidth: false,
            isCourse: true, hasFooter: true, laneCount: 1,
            title: "分布式数据库系统", leadingPadding: 4.5, trailingPadding: 4
        )
        #expect(!smartCard.showFooter)
        #expect(smartCard.titleLineLimit == 2)
    }

    @Test
    func estimatedTitleLineCountUsesConservativeCJKGlyphWeights() {
        #expect(WidgetWeekLayoutEngine.estimatedTitleLineCount("", fontSize: 8, availableWidth: 30) == 1)
        #expect(WidgetWeekLayoutEngine.estimatedTitleLineCount("分布式数据库系统", fontSize: 8, availableWidth: 24) == 3)
        #expect(WidgetWeekLayoutEngine.estimatedTitleLineCount("人工智能安全", fontSize: 8, availableWidth: 48) == 1)
        #expect(WidgetWeekLayoutEngine.estimatedTitleLineCount("ABCDEF", fontSize: 8, availableWidth: 20) == 2)
    }

    @Test
    func timelineCoversEveningTransitionsAndRefreshesWithinFifteenMinutes() throws {
        let cal = Calendar.current
        let morning = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 8, minute: 0)))
        let evening = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 23, minute: 36)))
        let specs: [(String, String)] = [
            ("08:30", "10:05"), ("10:15", "11:50"), ("14:00", "15:20"),
            ("15:30", "17:30"), ("17:30", "18:00"), ("18:00", "19:00"),
            ("19:00", "20:30"), ("20:30", "20:50"), ("20:50", "21:50")
        ]
        let items = specs.enumerated().map { index, spec in
            WidgetCourseItem(
                id: "c_\(index)",
                title: "课程\(index)",
                location: "A\(index)",
                teacher: nil,
                startTime: spec.0,
                endTime: spec.1,
                startSection: 1,
                endSection: 2,
                colorHex: "#5B7FB5",
                isOngoing: index == 3,
                minutesUntilStart: index == 4 ? 120 : nil,
                isCourse: true
            )
        }
        let payload = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 16,
            todayDateString: "2026-12-16",
            todayClasses: items
        )

        let dates = WidgetWeekLayoutEngine.upcomingTransitionDates(for: payload, from: morning, maxCount: 48)
        #expect(dates.count > 8)
        let lastTransition = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 21, minute: 50)))
        let midnight = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 0)))
        #expect(dates.contains(lastTransition))
        #expect(dates.last == midnight)

        // At 23:36 the latest entry must be 21:50 (all classes finished), never a stale 15:30 entry.
        let latestBeforeNight = try #require(dates.last(where: { $0 <= evening }))
        #expect(latestBeforeNight == lastTransition)
        let live = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: latestBeforeNight)
        #expect(live.todayClasses.allSatisfy { !$0.isOngoing && $0.minutesUntilStart == nil })
        #expect(live.nextClass == nil)

        let fallback = WidgetWeekLayoutEngine.nextTimelineRefreshDate(from: morning, calendar: cal)
        #expect(fallback == cal.date(byAdding: .minute, value: 15, to: morning))
        let lateNight = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 23, minute: 55)))
        let midnightRefresh = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 0, second: 5)))
        #expect(WidgetWeekLayoutEngine.nextTimelineRefreshDate(from: lateNight, calendar: cal) == midnightRefresh)
    }

    @Test
    func timelineCoversTomorrowMorningAfterMidnight() throws {
        let cal = Calendar.current
        let lateNight = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 23, minute: 50)))
        let morningCourse = WidgetCourseItem(
            id: "tomorrow_morning",
            title: "早八课程",
            location: "A101",
            teacher: nil,
            startTime: "08:30",
            endTime: "10:05",
            startSection: 1,
            endSection: 2,
            colorHex: "#5B7FB5",
            isCourse: true
        )
        let payload = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 16,
            todayDateString: "2026-12-16",
            todayClasses: [],
            weekSchedule: [
                WidgetDaySchedule(id: 3, dayName: "周三", dateString: "2026-12-16", courses: []),
                WidgetDaySchedule(id: 4, dayName: "周四", dateString: "2026-12-17", courses: [morningCourse])
            ]
        )
        let dates = WidgetWeekLayoutEngine.upcomingTransitionDates(for: payload, from: lateNight, maxCount: 48)
        let tomorrowStart = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 8, minute: 30)))
        let tomorrowEnd = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 10, minute: 5)))
        #expect(dates.contains(tomorrowStart))
        #expect(dates.contains(tomorrowEnd))
        let live = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: tomorrowStart)
        #expect(live.todayDateString == "2026-12-17")
        #expect(live.todayClasses.first?.isOngoing == true)

        // Production provider uses a short lookahead so only near transitions are archived; the
        // 15-minute fallback reload rebuilds the window and midnight stays as a rollover anchor.
        let morningCourse2 = WidgetCourseItem(
            id: "late_morning", title: "后一节", location: "A102", teacher: nil,
            startTime: "10:15", endTime: "11:50", startSection: 3, endSection: 4,
            colorHex: "#56A3A6", isCourse: true
        )
        let nearPayload = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 16,
            todayDateString: "2026-12-16",
            todayClasses: [morningCourse, morningCourse2]
        )
        let nearNow = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 8, minute: 15)))
        let nearDates = WidgetWeekLayoutEngine.upcomingTransitionDates(
            for: nearPayload, from: nearNow, maxCount: 4, lookaheadMinutes: 20
        )
        #expect(nearDates.count <= 4)
        #expect(nearDates.contains(tomorrowStart) == false)
        let nextStart = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 8, minute: 30)))
        #expect(nearDates.contains(nextStart))
        #expect(nearDates.last == cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 0)))
    }

    @Test
    func prioritizeTodayItemsReturnsEmptyWhenEveryItemHasFinished() {
        let finished = (0..<5).map { index in
            WidgetCourseItem(
                id: "done_\(index)",
                title: "已完成\(index)",
                location: nil,
                teacher: nil,
                startTime: String(format: "%02d:00", 8 + index),
                endTime: String(format: "%02d:45", 8 + index),
                startSection: 1,
                endSection: 1,
                colorHex: "#8E8E93",
                isOngoing: false,
                minutesUntilStart: nil,
                isCourse: false
            )
        }
        let two = WidgetWeekLayoutEngine.prioritizeTodayItems(Array(finished.prefix(2)), limit: 3)
        #expect(two.visible.isEmpty)
        #expect(two.remainingCount == 0)
        let five = WidgetWeekLayoutEngine.prioritizeTodayItems(finished, limit: 3)
        #expect(five.visible.isEmpty)
        #expect(five.remainingCount == 0)
    }

    @Test
    func todayWidgetNowMinuteUsesReferenceDateAndDenseTransitionsStayWithinBudget() throws {
        let cal = Calendar.current
        let afternoon = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 14, minute: 30)))
        #expect(WidgetWeekLayoutEngine.minutesFromMidnight(for: afternoon, calendar: cal) == 870)

        // Multiple transitions inside the 20-minute refresh window must not be crowded out by
        // the midnight anchor; the 15-minute fallback still schedules midnight refresh.
        let first = WidgetCourseItem(
            id: "near_1", title: "短课一", location: nil, teacher: nil,
            startTime: "08:05", endTime: "08:07", startSection: 1, endSection: 1, colorHex: "#5B7FB5"
        )
        let second = WidgetCourseItem(
            id: "near_2", title: "短课二", location: nil, teacher: nil,
            startTime: "08:07", endTime: "08:09", startSection: 1, endSection: 1, colorHex: "#56A3A6"
        )
        let payload = WidgetTimelinePayload(
            semesterName: "2026秋",
            currentWeek: 16,
            todayDateString: "2026-12-21",
            todayClasses: [first, second]
        )
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 8, minute: 0)))
        let dates = WidgetWeekLayoutEngine.upcomingTransitionDates(
            for: payload, from: now, maxCount: 4, lookaheadMinutes: 20
        )
        let transition = { (hour: Int, minute: Int) in
            cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: hour, minute: minute))
        }
        #expect(dates.count == 4)
        #expect(dates.contains(try #require(transition(8, 5))))
        #expect(dates.contains(try #require(transition(8, 7))))
        #expect(dates.contains(try #require(transition(8, 9))))
        #expect(dates.last == transition(8, 9))
    }

    @Test
    func gridLinkBudgetCapsDenseCoursesAndKeepsRoutineEventsStatic() {
        func block(id: String, isCourse: Bool) -> WidgetPositionedBlock {
            WidgetPositionedBlock(
                item: WidgetCourseItem(
                    id: id, title: id, location: nil, teacher: nil,
                    startTime: "08:00", endTime: "09:00", startSection: 1, endSection: 2,
                    colorHex: "#5B7FB5", isCourse: isCourse
                ),
                startFraction: 0, endFraction: 0.2, laneIndex: 0, laneCount: 1
            )
        }
        let courses = (0..<42).map { block(id: "course_\($0)", isCourse: true) }
        let denseCourseDays = [Array(courses.prefix(21)), Array(courses.dropFirst(21))]
        let linkedCourses = WidgetWeekLayoutEngine.gridLinkableItemIDs(blocksByDay: denseCourseDays)
        #expect(linkedCourses.count == 36)
        #expect(linkedCourses.contains("course_0"))
        #expect(linkedCourses.contains("course_35"))
        #expect(!linkedCourses.contains("course_36"))

        // Routine-heavy dense grids preserve the existing Build 56 behavior: only courses stay linked.
        let events = (0..<40).map { block(id: "event_\($0)", isCourse: false) }
        let mixed = WidgetWeekLayoutEngine.gridLinkableItemIDs(
            blocksByDay: [[block(id: "course_a", isCourse: true), block(id: "course_b", isCourse: true)] + events]
        )
        #expect(mixed == ["course_a", "course_b"])

        let normal = WidgetWeekLayoutEngine.gridLinkableItemIDs(
            blocksByDay: [[block(id: "course_x", isCourse: true), block(id: "event_x", isCourse: false)]]
        )
        #expect(normal == ["course_x", "event_x"])
    }

    @Test
    func prioritizeTodayItemsNeverPadsWithFinishedItemsAtEndOfDay() {
        let finished = (0..<4).map { index in
            WidgetCourseItem(
                id: "finished_\(index)",
                title: "已结束\(index)",
                location: nil,
                teacher: nil,
                startTime: String(format: "%02d:00", 8 + index),
                endTime: String(format: "%02d:45", 8 + index),
                startSection: 1,
                endSection: 1,
                colorHex: "#8E8E93",
                isCourse: false
            )
        }
        let upcoming1 = WidgetCourseItem(
            id: "upcoming_1", title: "晚间学习", location: nil, teacher: nil,
            startTime: "18:00", endTime: "19:00", startSection: 9, endSection: 10,
            colorHex: "#5B7FB5", isOngoing: false, minutesUntilStart: 300, isCourse: false
        )
        let upcoming2 = WidgetCourseItem(
            id: "upcoming_2", title: "复盘", location: nil, teacher: nil,
            startTime: "20:00", endTime: "20:30", startSection: 11, endSection: 11,
            colorHex: "#A5998C", isOngoing: false, minutesUntilStart: 420, isCourse: false
        )

        let result = WidgetWeekLayoutEngine.prioritizeTodayItems(finished + [upcoming1, upcoming2], limit: 3)
        #expect(result.visible.map(\.id) == ["upcoming_1", "upcoming_2"])
        #expect(result.remainingCount == 0)
        #expect(result.visible.allSatisfy { !$0.id.hasPrefix("finished_") })
    }
}
