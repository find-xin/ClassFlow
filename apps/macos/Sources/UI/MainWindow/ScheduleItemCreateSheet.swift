import SwiftUI
import ClassFlowCore

/// Comprehensive creation modal for the Schedule tab, modeled after macOS native Calendar.
/// Supports both "日程 (Event)" (with exact start/end time or period range, recurrence, reminders, and tags)
/// and "待办 (Task)" (todos, priorities, and optional focus estimation).
public struct ScheduleItemCreateSheet: View {
    @Bindable public var appState: AppState
    public var onDismiss: () -> Void

    public enum ItemMode: String, CaseIterable, Identifiable {
        case event = "日程"
        case task = "待办"
        public var id: String { rawValue }
    }

    public enum EventTimeMode: String, CaseIterable, Identifiable {
        case bySection = "按作息节次"
        case byTime = "按具体时间"
        public var id: String { rawValue }
    }

    public enum EventFrequency: String, CaseIterable, Identifiable {
        case none = "不重复"
        case daily = "每天"
        case workdays = "工作日 (周一至周五)"
        case weekends = "周末 (周六周日)"
        case weekly = "每周"
        case biweekly = "每两周"
        case monthly = "每月"
        case customDays = "自定义每周某几天"
        case customWeeks = "按周次重复"
        public var id: String { rawValue }

        public var internalCode: String {
            switch self {
            case .none: return "none"
            case .daily: return "daily"
            case .workdays: return "workdays"
            case .weekends: return "weekends"
            case .weekly: return "weekly"
            case .biweekly: return "biweekly"
            case .monthly: return "monthly"
            case .customDays: return "customDays"
            case .customWeeks: return "customWeeks"
            }
        }

        public init(internalCode: String) {
            let norm = AppState.normalizeFrequency(internalCode)
            switch norm {
            case "daily": self = .daily
            case "workdays": self = .workdays
            case "weekends": self = .weekends
            case "weekly": self = .weekly
            case "biweekly": self = .biweekly
            case "monthly": self = .monthly
            case "customDays": self = .customDays
            case "customWeeks": self = .customWeeks
            default: self = .none
            }
        }
    }

    public enum AlertOption: String, CaseIterable, Identifiable {
        case none = "无提醒"
        case atTime = "日程开始时"
        case min5 = "提前 5 分钟"
        case min10 = "提前 10 分钟"
        case custom = "保留自定义提醒"
        case min15 = "提前 15 分钟"
        case min30 = "提前 30 分钟"
        case hour1 = "提前 1 小时"
        case day1 = "提前 1 天"
        public var id: String { rawValue }

        public var minutesBefore: Int? {
            switch self {
            case .none: return nil
            case .atTime: return 0
            case .min5: return 5
            case .min10: return 10
            case .custom: return nil
            case .min15: return 15
            case .min30: return 30
            case .hour1: return 60
            case .day1: return 1440
            }
        }

        public init(minutesBefore: Int?) {
            switch minutesBefore {
            case 0: self = .atTime
            case 5: self = .min5
            case 10: self = .min10
            case 15: self = .min15
            case 30: self = .min30
            case 60: self = .hour1
            case 1440: self = .day1
            case nil: self = .none
            default: self = .custom
            }
        }

        public func resolvedMinutes(preserving value: Int?) -> Int? {
            self == .custom ? value : minutesBefore
        }
    }

    public let editingEvent: CalendarEvent?
    public let editingTask: PomodoroTask?

    @State private var mode: ItemMode = .event

    // MARK: - Event Fields
    @State private var eventTitle: String = ""
    @State private var eventDate: Date = Date()
    @State private var eventEndDate: Date = Date()
    @State private var isAllDay: Bool = false
    @State private var timeMode: EventTimeMode = .bySection
    @State private var startSection: Int = 1
    @State private var endSection: Int = 2
    @State private var startTimeStr: String = "09:00"
    @State private var endTimeStr: String = "10:30"
    @State private var frequency: EventFrequency = .none
    @State private var intervalWeeks: Int = 1
    @State private var customDaysOfWeek: Set<Int> = [1, 2, 3, 4, 5]
    @State private var customWeeks: Set<Int> = Set(1...16)
    @State private var endRepeatType: String = "never" // "never", "untilDate", "count"
    @State private var endRepeatUntil: Date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State private var endRepeatCount: Int = 10
    @State private var excludedDates: [String] = []
    @State private var location: String = ""
    @State private var alertOption: AlertOption = .min15
    @State private var eventColor: String = "#FF5A5F"
    @State private var eventNotes: String = ""

    // MARK: - Task Fields
    @State private var taskTitle: String = ""
    @State private var selectedCourseId: UUID? = nil
    @State private var hasStartDate: Bool = false
    @State private var taskStartDate: Date = Date()
    @State private var hasDueDate: Bool = true
    @State private var taskDueDate: Date = Date()
    @State private var taskFrequency: EventFrequency = .none
    @State private var taskPriority: TaskPriority = .medium
    @State private var targetMinutes: Int = 45
    @State private var taskNotes: String = ""

    private static let isoDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private static let isoDateTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df
    }()

    private let colors = [
        "#FF5A5F", "#5B7FB5", "#56A3A6", "#E37B75",
        "#8E7DBE", "#E8A87C", "#7BB38E", "#457B9D"
    ]

    private var availableSections: [SectionTime] {
        let secs = appState.currentSemester?.sections ?? []
        return secs.isEmpty ? Semester.standardDefaultSections : secs
    }

    private var maxSemesterWeeks: Int {
        appState.currentSemester?.totalWeeks ?? 20
    }

    public init(
        appState: AppState,
        initialMode: ItemMode = .event,
        editingEvent: CalendarEvent? = nil,
        editingTask: PomodoroTask? = nil,
        prefilledDayOfWeek: Int? = nil,
        prefilledSection: Int? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.appState = appState
        self.editingEvent = editingEvent
        self.editingTask = editingTask
        self.onDismiss = onDismiss
        let maxWeeks = appState.currentSemester?.totalWeeks ?? 20

        if let ev = editingEvent {
            self._mode = State(initialValue: .event)
            self._eventTitle = State(initialValue: ev.title)
            self._isAllDay = State(initialValue: ev.isAllDay)
            self._location = State(initialValue: ev.location ?? "")
            self._eventNotes = State(initialValue: ev.description ?? "")
            self._eventColor = State(initialValue: ev.color)
            self._frequency = State(initialValue: EventFrequency(internalCode: ev.frequency ?? "none"))
            self._customDaysOfWeek = State(initialValue: ev.customDaysOfWeek ?? [1, 2, 3, 4, 5])
            self._customWeeks = State(initialValue: ev.customWeeks ?? Set(1...maxWeeks))
            self._endRepeatType = State(initialValue: ev.endRepeatType ?? "never")
            self._endRepeatCount = State(initialValue: max(1, ev.endRepeatCount ?? 10))
            self._alertOption = State(initialValue: AlertOption(minutesBefore: ev.alertMinutesBefore))
            self._excludedDates = State(initialValue: ev.excludedDates)

            let df = Self.isoDateFormatter
            if let sDate = ev.startDate, let d = df.date(from: sDate) {
                self._eventDate = State(initialValue: d)
                self._eventEndDate = State(initialValue: d)
            } else if let prefix10 = ev.startTime.split(separator: " ").first.map(String.init), let d = df.date(from: prefix10) {
                self._eventDate = State(initialValue: d)
                self._eventEndDate = State(initialValue: d)
            }

            if let eDate = ev.endDate, let d = df.date(from: eDate) {
                self._eventEndDate = State(initialValue: d)
            }

            if let until = ev.endRepeatUntil, let d = df.date(from: until) {
                self._endRepeatUntil = State(initialValue: d)
            }

            if ev.timeMode == "sections", let startSec = ev.startSection {
                self._timeMode = State(initialValue: .bySection)
                self._startSection = State(initialValue: startSec)
                self._endSection = State(initialValue: max(startSec, ev.endSection ?? startSec))
            } else {
                self._timeMode = State(initialValue: .byTime)
                if ev.startTime.count >= 16 { self._startTimeStr = State(initialValue: String(ev.startTime.dropFirst(11).prefix(5))) }
                if ev.endTime.count >= 16 { self._endTimeStr = State(initialValue: String(ev.endTime.dropFirst(11).prefix(5))) }
            }
        } else if let tk = editingTask {
            self._mode = State(initialValue: .task)
            self._taskTitle = State(initialValue: tk.title)
            self._selectedCourseId = State(initialValue: tk.courseId)
            self._taskNotes = State(initialValue: tk.notes ?? "")
            self._targetMinutes = State(initialValue: max(5, min(480, tk.targetMinutes ?? 45)))
            self._taskPriority = State(initialValue: tk.priority)
            self._taskFrequency = State(initialValue: EventFrequency(internalCode: tk.frequency ?? "none"))
            self._customDaysOfWeek = State(initialValue: tk.customDaysOfWeek ?? [1, 2, 3, 4, 5])
            let clampedWeeks = (tk.customWeeks ?? Set(1...max(1, maxWeeks))).filter { $0 >= 1 && $0 <= max(1, maxWeeks) }
            self._customWeeks = State(initialValue: clampedWeeks.isEmpty ? Set(1...max(1, maxWeeks)) : clampedWeeks)
            self._endRepeatType = State(initialValue: tk.endRepeatType ?? "never")
            self._endRepeatCount = State(initialValue: max(1, tk.endRepeatCount ?? 10))
            let df = Self.isoDateFormatter
            if let s = tk.startDate, let d = df.date(from: s) {
                self._hasStartDate = State(initialValue: true)
                self._taskStartDate = State(initialValue: d)
            }
            if let until = tk.endRepeatUntil, let d = df.date(from: until) {
                self._endRepeatUntil = State(initialValue: d)
            }
            let dfDue = Self.isoDateTimeFormatter
            if let due = tk.dueDate, let d = dfDue.date(from: due) ?? df.date(from: String(due.prefix(10))) {
                self._hasDueDate = State(initialValue: true)
                self._taskDueDate = State(initialValue: d)
            } else {
                self._hasDueDate = State(initialValue: false)
            }
        } else {
            self._mode = State(initialValue: initialMode)
            self._customWeeks = State(initialValue: Set(1...max(1, maxWeeks)))

            if let sec = prefilledSection {
                self._startSection = State(initialValue: sec)
                self._endSection = State(initialValue: sec)
                self._timeMode = State(initialValue: .bySection)
            }

            if let sem = appState.currentSemester {
                let targetDay = prefilledDayOfWeek ?? appState.selectedDayOfWeek
                let weekDates = appState.timelineEngine.weekCalculator.dateStringsInWeek(
                    weekNumber: appState.selectedWeek,
                    semesterStartDate: sem.startDate
                )
                if targetDay - 1 < weekDates.count {
                    if let targetDate = Self.isoDateFormatter.date(from: weekDates[targetDay - 1]) {
                        self._eventDate = State(initialValue: targetDate)
                        self._eventEndDate = State(initialValue: targetDate)
                    }
                }
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: onDismiss) {
                    Text("取消")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Spacer()

                if editingEvent != nil || editingTask != nil {
                    Text(editingEvent != nil ? "编辑日程" : "编辑待办")
                        .font(.system(size: 15, weight: .bold))
                } else {
                    // Mode Picker (日程 vs 待办)
                    Picker("", selection: $mode) {
                        ForEach(ItemMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }

                Spacer()

                Button(action: handleSave) {
                    Text((editingEvent != nil || editingTask != nil) ? "保存" : "添加")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(canSave ? .accentColor : .secondary.opacity(0.4))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canSave)
                .keyboardShortcut("s", modifiers: .command)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)

            Divider()

            ScrollView {
                VStack(spacing: 16) {
                    if mode == .event {
                        eventFormView
                    } else {
                        taskFormView
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 480, height: 580)
    }

    private static func parseClockMinutes(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    private static func normalizedClock(_ text: String) -> String? {
        guard let mins = parseClockMinutes(text) else { return nil }
        return String(format: "%02d:%02d", mins / 60, mins % 60)
    }

    private var canSave: Bool {
        if mode == .event {
            guard !eventTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if frequency == .customWeeks && customWeeks.isEmpty { return false }
            if !isAllDay && timeMode == .byTime {
                guard let s = Self.parseClockMinutes(startTimeStr),
                      let e = Self.parseClockMinutes(endTimeStr),
                      e > s else { return false }
            }
            return true
        } else {
            guard !taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if taskFrequency == .customWeeks && customWeeks.isEmpty { return false }
            return true
        }
    }

    // MARK: - Event Form (Mac Native Calendar Inspired)

    private var eventFormView: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Title & Color
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    TextField("日程标题 (如：学院例会 / 期中考试)", text: $eventTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .medium))

                    Circle()
                        .fill(Color(hex: eventColor))
                        .frame(width: 18, height: 18)
                }
                .padding(14)

                Divider()

                // Color Picker Row
                HStack(spacing: 8) {
                    Text("标记颜色")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Spacer()
                    CompactColorPickerRow(selectedHex: $eventColor, presets: colors)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)

            // Date & Time Configuration
            VStack(spacing: 0) {
                // Date & All-Day Checkbox on same line (Native macOS Calendar style)
                HStack {
                    Text(frequency == .none ? "日期" : "起始日期")
                        .font(.system(size: 13, weight: .medium))
                    DatePicker("", selection: $eventDate, displayedComponents: .date)
                        .labelsHidden()
                    Spacer()
                    Toggle("全天日程", isOn: $isAllDay)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                if frequency == .none && isAllDay {
                    Divider()
                    HStack {
                        Text("结束日期")
                            .font(.system(size: 13, weight: .medium))
                        DatePicker("", selection: $eventEndDate, displayedComponents: .date)
                            .labelsHidden()
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                if !isAllDay {
                    Divider()

                    // Time Mode Picker (按作息节次 vs 按具体时间)
                    HStack {
                        Text("时间模式")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("", selection: $timeMode) {
                            ForEach(EventTimeMode.allCases) { tm in
                                Text(tm.rawValue).tag(tm)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    Divider()

                    if timeMode == .bySection {
                        // By Section
                        HStack(spacing: 8) {
                            Text("节次范围")
                                .font(.system(size: 13))
                            Spacer()
                            Picker("", selection: $startSection) {
                                ForEach(availableSections) { s in
                                    Text("第 \(s.section) 节 (\(s.startTime))").tag(s.section)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .onChange(of: startSection) { _, newStart in
                                if endSection < newStart {
                                    endSection = newStart
                                }
                            }

                            Text("至")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Picker("", selection: $endSection) {
                                ForEach(availableSections.filter { $0.section >= startSection }) { s in
                                    Text("第 \(s.section) 节 (\(s.endTime))").tag(s.section)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    } else {
                        // By Exact Time
                        HStack(spacing: 8) {
                            Text("单次起止时间")
                                .font(.system(size: 13))
                            Spacer()
                            TextField("09:00", text: $startTimeStr)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                            Text("至")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("10:30", text: $endTimeStr)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)

            // Recurrence & Reminder Card (Mac Calendar inspired)
            VStack(spacing: 0) {
                // Frequency
                HStack {
                    Text("重复频次")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $frequency) {
                        ForEach(EventFrequency.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                if frequency == .customDays || frequency == .customWeeks {
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        if frequency == .customDays {
                            // 生效星期 (日..六 segmented strip)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("生效星期")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                HStack(spacing: 4) {
                                    let dayLabels = [
                                        (7, "日"), (1, "一"), (2, "二"), (3, "三"),
                                        (4, "四"), (5, "五"), (6, "六")
                                    ]
                                    ForEach(dayLabels, id: \.0) { day, name in
                                        let isSelected = customDaysOfWeek.contains(day)
                                        Button(action: {
                                            if isSelected {
                                                if customDaysOfWeek.count > 1 {
                                                    customDaysOfWeek.remove(day)
                                                }
                                            } else {
                                                customDaysOfWeek.insert(day)
                                            }
                                        }) {
                                            Text(name)
                                                .font(.system(size: 12, weight: isSelected ? .bold : .regular))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 6)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .fill(isSelected ? Color(nsColor: .selectedControlColor).opacity(0.8) : Color(nsColor: .textBackgroundColor).opacity(0.6))
                                                )
                                                .foregroundColor(isSelected ? .white : .primary)
                                        }
                                        .buttonStyle(.plain)
                                        .contentShape(Rectangle())
                                    }
                                }
                            }
                        } else if frequency == .customWeeks {
                            // 学期生效周次 (按课表实际设置周数)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("学期生效周次 (共 \(maxSemesterWeeks) 周)")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("已选 \(customWeeks.count) 周")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                                WeekMatrixPickerView(selectedWeeks: $customWeeks, maxWeeks: maxSemesterWeeks, accentColor: Color(hex: eventColor))
                            }
                        }
                    }
                    .padding(12)
                }

                if frequency != .none {
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        // 重复终止条件设置
                        HStack {
                            Text("重复终止条件")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $endRepeatType) {
                                Text("从不终止 (一直重复)").tag("never")
                                Text("按日期终止 (指定最后一天)").tag("untilDate")
                                Text("按次数终止 (达到次数后)").tag("count")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        if endRepeatType == "untilDate" {
                            HStack {
                                Text("最后重复日期:")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Spacer()
                                DatePicker("", selection: $endRepeatUntil, displayedComponents: .date)
                                    .labelsHidden()
                            }
                        } else if endRepeatType == "count" {
                            HStack {
                                Text("发生次数:")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Stepper("共重复 \(endRepeatCount) 次后停止", value: $endRepeatCount, in: 1...100)
                                    .font(.system(size: 12))
                            }
                        }
                    }
                    .padding(12)
                }

                if editingEvent != nil && !excludedDates.isEmpty {
                    Divider()
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("已单独跳过 \(excludedDates.count) 个日期")
                                .font(.system(size: 12, weight: .medium))
                            let preview = excludedDates.prefix(3).joined(separator: "、")
                            let suffix = excludedDates.count > 3 ? " 等" : ""
                            Text(preview + suffix)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("恢复全部") {
                            withAnimation {
                                excludedDates = []
                            }
                        }
                        .font(.system(size: 12))
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }

                Divider()

                // Alert Reminder
                HStack {
                    Text("提醒通知")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $alertOption) {
                        ForEach(AlertOption.allCases.filter { $0 != .custom || editingEvent?.alertMinutesBefore != nil }) { opt in
                            Text(opt == .custom ? "提前 \(editingEvent?.alertMinutesBefore ?? 0) 分钟" : opt.rawValue).tag(opt)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)

            // Location & Notes
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                    TextField("地点 / 线上会议房间号 (选填)", text: $location)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                    TextField("备注说明 (选填)", text: $eventNotes, axis: .vertical)
                        .lineLimit(3...8)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)
        }
    }

    // MARK: - Task Form (Tasks / ToDo)

    private var taskFormView: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Task Title
            VStack(spacing: 0) {
                TextField("待办事项名称 (如：完成编译原理大作业)", text: $taskTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .padding(14)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)

            // Course Linkage & Priority
            VStack(spacing: 0) {
                HStack {
                    Text("关联课程")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $selectedCourseId) {
                        Text("无关联课程").tag(UUID?.none)
                        ForEach(appState.courses) { c in
                            Text(c.name).tag(UUID?.some(c.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Text("优先级")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $taskPriority) {
                        Text("普通").tag(TaskPriority.low)
                        Text("重要").tag(TaskPriority.medium)
                        Text("紧急").tag(TaskPriority.high)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Toggle("设置开始日期", isOn: $hasStartDate)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    if hasStartDate {
                        DatePicker("", selection: $taskStartDate, displayedComponents: .date)
                            .labelsHidden()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Toggle("设置截止时间", isOn: $hasDueDate)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    if hasDueDate {
                        DatePicker("", selection: $taskDueDate, displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Text("重复频次")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $taskFrequency) {
                        ForEach(EventFrequency.allCases) { freq in
                            Text(freq.rawValue).tag(freq)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                if taskFrequency == .customDays || taskFrequency == .customWeeks {
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        if taskFrequency == .customDays {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("生效星期")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                HStack(spacing: 4) {
                                    let dayLabels = [
                                        (7, "日"), (1, "一"), (2, "二"), (3, "三"),
                                        (4, "四"), (5, "五"), (6, "六")
                                    ]
                                    ForEach(dayLabels, id: \.0) { day, name in
                                        let isSelected = customDaysOfWeek.contains(day)
                                        Button(action: {
                                            if isSelected {
                                                if customDaysOfWeek.count > 1 {
                                                    customDaysOfWeek.remove(day)
                                                }
                                            } else {
                                                customDaysOfWeek.insert(day)
                                            }
                                        }) {
                                            Text(name)
                                                .font(.system(size: 12, weight: isSelected ? .bold : .regular))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 6)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .fill(isSelected ? Color(nsColor: .selectedControlColor).opacity(0.8) : Color(nsColor: .textBackgroundColor).opacity(0.6))
                                                )
                                                .foregroundColor(isSelected ? .white : .primary)
                                        }
                                        .buttonStyle(.plain)
                                        .contentShape(Rectangle())
                                    }
                                }
                            }
                        } else if taskFrequency == .customWeeks {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("学期生效周次 (共 \(maxSemesterWeeks) 周)")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("已选 \(customWeeks.count) 周")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                                WeekMatrixPickerView(selectedWeeks: $customWeeks, maxWeeks: maxSemesterWeeks, accentColor: Color(hex: eventColor))
                            }
                        }
                    }
                    .padding(12)
                }

                if taskFrequency != .none {
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("重复终止条件")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $endRepeatType) {
                                Text("从不终止 (一直重复)").tag("never")
                                Text("按日期终止 (指定最后一天)").tag("untilDate")
                                Text("按次数终止 (达到次数后)").tag("count")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        if endRepeatType == "untilDate" {
                            HStack {
                                Text("最后重复日期:")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Spacer()
                                DatePicker("", selection: $endRepeatUntil, displayedComponents: .date)
                                    .labelsHidden()
                            }
                        } else if endRepeatType == "count" {
                            HStack {
                                Text("发生次数:")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Stepper("共重复 \(endRepeatCount) 次后停止", value: $endRepeatCount, in: 1...100)
                                    .font(.system(size: 12))
                            }
                        }
                    }
                    .padding(12)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)

            // Focus Estimation (Only shown if study module is enabled)
            if appState.settings.enableStudyModule {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text("预计专注时长")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        TextField("45", value: $targetMinutes, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 52)
                            .multilineTextAlignment(.center)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        Text("分钟")
                            .font(.system(size: 12.5))
                            .foregroundColor(.secondary)
                        Stepper("", value: $targetMinutes, in: 5...480, step: 15)
                            .labelsHidden()
                    }

                    HStack(spacing: 8) {
                        ForEach([15, 30, 45, 60, 90, 120], id: \.self) { mins in
                            Button(action: { targetMinutes = mins }) {
                                Text("\(mins)m")
                                    .font(.system(size: 11.5, weight: targetMinutes == mins ? .bold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule()
                                            .fill(targetMinutes == mins ? Color.accentColor : Color(nsColor: .textBackgroundColor).opacity(0.6))
                                    )
                                    .foregroundColor(targetMinutes == mins ? .white : .primary)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor))
                .cornerRadius(12)
            }

            // Task Notes
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                    TextField("待办详情与备忘说明 (选填)", text: $taskNotes, axis: .vertical)
                        .lineLimit(3...8)
                        .textFieldStyle(.plain)
                }
                .padding(14)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(12)
        }
    }

    // MARK: - Save Handling

    private func handleSave() {
        if mode == .event {
            saveCalendarEvent()
        } else {
            saveTask()
        }
        onDismiss()
    }

    private func saveCalendarEvent() {
        let df = Self.isoDateFormatter
        let datePart = df.string(from: eventDate)

        let resolvedStart: String
        let resolvedEnd: String
        var resolvedStartSec = startSection
        var resolvedEndSec = max(startSection, endSection)

        if isAllDay {
            resolvedStart = "\(datePart) 00:00"
            resolvedEnd = "\(datePart) 23:59"
            resolvedStartSec = 1
            resolvedEndSec = max(1, availableSections.count)
        } else if timeMode == .bySection {
            let sTime = availableSections.first(where: { $0.section == resolvedStartSec })?.startTime ?? "08:00"
            let eTime = availableSections.first(where: { $0.section == resolvedEndSec })?.endTime ?? "09:35"
            resolvedStart = "\(datePart) \(sTime)"
            resolvedEnd = "\(datePart) \(eTime)"
        } else {
            let normStart = Self.normalizedClock(startTimeStr) ?? "09:00"
            let normEnd = Self.normalizedClock(endTimeStr) ?? "10:30"
            resolvedStart = "\(datePart) \(normStart)"
            resolvedEnd = "\(datePart) \(normEnd)"
            // Dynamically match start & end sections for accurate section-based queries
            let startMatch = availableSections.first(where: { $0.endTime >= normStart })?.section ?? 1
            let endMatch = availableSections.last(where: { $0.startTime <= normEnd })?.section ?? startMatch
            resolvedStartSec = min(startMatch, endMatch)
            resolvedEndSec = max(startMatch, endMatch)
        }

        let safeEndDate = max(eventDate, eventEndDate)
        let resolvedEndDate = (frequency == .none && isAllDay) ? df.string(from: safeEndDate) : nil
        let trimmedLoc = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = eventNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedEndRepeatType = (frequency != .none) ? endRepeatType : "never"
        let resolvedEndRepeatUntil = (frequency != .none && endRepeatType == "untilDate") ? df.string(from: max(eventDate, endRepeatUntil)) : nil
        let resolvedEndRepeatCount = (frequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil

        if let existing = editingEvent {
            var updated = existing
            updated.title = eventTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.startTime = resolvedStart
            updated.endTime = resolvedEnd
            updated.isAllDay = isAllDay
            updated.timeMode = timeMode == .bySection ? "sections" : "time"
            updated.location = trimmedLoc.isEmpty ? nil : trimmedLoc
            updated.description = trimmedNotes.isEmpty ? nil : trimmedNotes
            updated.color = eventColor
            updated.startSection = resolvedStartSec
            updated.endSection = resolvedEndSec
            updated.alertMinutesBefore = alertOption.resolvedMinutes(preserving: editingEvent?.alertMinutesBefore)
            updated.frequency = frequency.internalCode
            updated.customWeeks = (frequency == .customWeeks) ? customWeeks : nil
            updated.customDaysOfWeek = (frequency == .customDays) ? customDaysOfWeek : nil
            updated.startDate = datePart
            updated.endDate = resolvedEndDate
            updated.endRepeatType = resolvedEndRepeatType
            updated.endRepeatUntil = resolvedEndRepeatUntil
            updated.endRepeatCount = resolvedEndRepeatCount
            updated.excludedDates = excludedDates
            appState.updateCalendarEvent(
                CalendarEditorPreservation.apply(original: existing, draft: updated, preserveExclusions: false),
                preserveExclusions: false
            )
        } else {
            let newEvent = CalendarEvent(
                id: UUID(),
                calendarId: UUID(),
                semesterId: appState.currentSemester?.id,
                title: eventTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                startTime: resolvedStart,
                endTime: resolvedEnd,
                isAllDay: isAllDay,
                timeMode: timeMode == .bySection ? "sections" : "time",
                location: trimmedLoc.isEmpty ? nil : trimmedLoc,
                description: trimmedNotes.isEmpty ? nil : trimmedNotes,
                recurrenceRule: nil,
                color: eventColor,
                startSection: resolvedStartSec,
                endSection: resolvedEndSec,
                alertMinutesBefore: alertOption.resolvedMinutes(preserving: editingEvent?.alertMinutesBefore),
                frequency: frequency.internalCode,
                customWeeks: (frequency == .customWeeks) ? customWeeks : nil,
                customDaysOfWeek: (frequency == .customDays) ? customDaysOfWeek : nil,
                startDate: datePart,
                endDate: resolvedEndDate,
                intervalWeeks: nil,
                endRepeatType: resolvedEndRepeatType,
                endRepeatUntil: resolvedEndRepeatUntil,
                endRepeatCount: resolvedEndRepeatCount
            )
            appState.addCalendarEvent(newEvent)
        }
    }

    private func saveTask() {
        let dfDate = Self.isoDateFormatter
        let dfDue = Self.isoDateTimeFormatter

        let clampedMinutes = max(5, min(480, targetMinutes))
        let startStr = hasStartDate ? dfDate.string(from: taskStartDate) : nil
        let effectiveDueDate = hasStartDate ? max(taskStartDate, taskDueDate) : taskDueDate
        let dueStr = hasDueDate ? dfDue.string(from: effectiveDueDate) : nil

        let matchedCourse = appState.courses.first(where: { $0.id == selectedCourseId })
        let trimmedNotes = taskNotes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = editingTask {
            var updated = existing
            updated.title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.courseId = selectedCourseId
            updated.courseName = matchedCourse?.name
            updated.estimatedPomodoros = max(1, (clampedMinutes + 24) / 25)
            updated.targetMinutes = clampedMinutes
            updated.priority = taskPriority
            updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
            updated.startDate = startStr
            updated.dueDate = dueStr
            updated.frequency = taskFrequency.internalCode
            updated.customDaysOfWeek = (taskFrequency == .customDays) ? customDaysOfWeek : nil
            updated.customWeeks = (taskFrequency == .customWeeks) ? customWeeks : nil
            updated.endRepeatType = (taskFrequency != .none) ? endRepeatType : "never"
            updated.endRepeatUntil = (taskFrequency != .none && endRepeatType == "untilDate") ? dfDate.string(from: endRepeatUntil) : nil
            updated.endRepeatCount = (taskFrequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil
            appState.updatePomodoroTask(updated)
        } else {
            let newTask = PomodoroTask(
                id: UUID(),
                semesterId: appState.currentSemester?.id,
                title: taskTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                courseId: selectedCourseId,
                courseName: matchedCourse?.name,
                estimatedPomodoros: max(1, (clampedMinutes + 24) / 25),
                targetMinutes: clampedMinutes,
                completedPomodoros: 0,
                totalFocusMinutes: 0,
                isCompleted: false,
                priority: taskPriority,
                notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                startDate: startStr,
                dueDate: dueStr,
                frequency: taskFrequency.internalCode,
                customDaysOfWeek: (taskFrequency == .customDays) ? customDaysOfWeek : nil,
                customWeeks: (taskFrequency == .customWeeks) ? customWeeks : nil,
                endRepeatType: (taskFrequency != .none) ? endRepeatType : "never",
                endRepeatUntil: (taskFrequency != .none && endRepeatType == "untilDate") ? dfDate.string(from: endRepeatUntil) : nil,
                endRepeatCount: (taskFrequency != .none && endRepeatType == "count") ? endRepeatCount : nil
            )
            appState.addPomodoroTask(newTask)
        }
    }
}
