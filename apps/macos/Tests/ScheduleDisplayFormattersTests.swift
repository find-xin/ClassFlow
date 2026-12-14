import Testing
@testable import ClassFlow

@Suite("ScheduleDisplayFormattersTests")
struct ScheduleDisplayFormattersTests {
    @Test
    func frequencyLabelsNormalizeLegacyEnglishAndChineseValues() {
        #expect(ScheduleDisplayFormatters.frequencyLabel(nil) == nil)
        #expect(ScheduleDisplayFormatters.frequencyLabel("   ") == nil)
        #expect(ScheduleDisplayFormatters.frequencyLabel("none") == nil)

        #expect(ScheduleDisplayFormatters.frequencyLabel("daily") == "每天")
        #expect(ScheduleDisplayFormatters.frequencyLabel("WorkDays") == "工作日")
        #expect(ScheduleDisplayFormatters.frequencyLabel("weekends") == "周末")
        #expect(ScheduleDisplayFormatters.frequencyLabel("weekly") == "每周")
        #expect(ScheduleDisplayFormatters.frequencyLabel("biweekly") == "每两周")
        #expect(ScheduleDisplayFormatters.frequencyLabel("隔周") == "每两周")
        #expect(ScheduleDisplayFormatters.frequencyLabel("monthly") == "每月")
        #expect(ScheduleDisplayFormatters.frequencyLabel("customdays") == "自定义日期")
        #expect(ScheduleDisplayFormatters.frequencyLabel("customweeks") == "自定义周次")
        #expect(ScheduleDisplayFormatters.frequencyLabel(" 每天 ") == "每天")
        #expect(ScheduleDisplayFormatters.frequencyLabel("每学期") == "每学期")
    }

    @Test
    func sectionRangeLabelsMatchCompactAndSpacedDesignTokens() {
        #expect(ScheduleDisplayFormatters.sectionRangeLabel(start: 3, end: 3) == "第3节")
        #expect(ScheduleDisplayFormatters.sectionRangeLabel(start: 3, end: 3, spaced: true) == "第 3 节")
        #expect(ScheduleDisplayFormatters.sectionRangeLabel(start: 3, end: 4) == "第3-4节")
        #expect(ScheduleDisplayFormatters.sectionRangeLabel(start: 3, end: 4, spaced: true) == "第 3-4 节")
    }
}
