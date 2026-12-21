package org.classflow

import org.classflow.ui.timetable.ScheduleFormLogic
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class ScheduleFormLogicTest {

    @Test
    fun frequencyLabelsMatchMacOrderIncludingBiweekly() {
        assertEquals(
            listOf(
                "不重复", "每天", "工作日 (周一至周五)", "周末 (周六周日)",
                "每周", "每两周", "每月", "自定义每周某几天", "按周次重复"
            ),
            ScheduleFormLogic.frequencyLabels
        )
        assertEquals("每两周", ScheduleFormLogic.frequencyLabel("biweekly"))
        assertEquals("biweekly", ScheduleFormLogic.frequencyCode("每两周"))
        assertEquals("不重复", ScheduleFormLogic.frequencyLabel("none"))
        assertEquals("工作日 (周一至周五)", ScheduleFormLogic.frequencyLabel("workday"))
    }

    @Test
    fun alertOptionsMirrorMacAndPreserveCustomMinutes() {
        val standard = ScheduleFormLogic.alertOptions(15).map { it.label }
        assertEquals(
            listOf(
                "无提醒", "日程开始时", "提前 5 分钟", "提前 10 分钟",
                "提前 15 分钟", "提前 30 分钟", "提前 1 小时", "提前 1 天"
            ),
            standard
        )
        val custom = ScheduleFormLogic.alertOptions(12)
        assertEquals(9, custom.size)
        assertEquals("custom", custom[4].code)
        assertEquals("提前 12 分钟", custom[4].label)
        assertEquals("custom", ScheduleFormLogic.alertCodeForMinutes(12))
        assertEquals(12, ScheduleFormLogic.resolveAlertMinutes("custom", 12))
        assertEquals(10, ScheduleFormLogic.resolveAlertMinutes("10", null))
        assertNull(ScheduleFormLogic.resolveAlertMinutes("none", 12))
    }

    @Test
    fun canSaveEventValidatesTitleWeeksAndTimeRange() {
        assertFalse(ScheduleFormLogic.canSaveEvent(" ", "不重复", emptySet(), false, "byTime", "09:00", "10:00"))
        assertFalse(ScheduleFormLogic.canSaveEvent("x", "按周次重复", emptySet(), false, "bySection", "09:00", "10:00"))
        assertTrue(ScheduleFormLogic.canSaveEvent("x", "按周次重复", setOf(1), false, "bySection", "09:00", "10:00"))
        assertFalse(ScheduleFormLogic.canSaveEvent("x", "不重复", emptySet(), false, "byTime", "10:00", "10:00"))
        assertFalse(ScheduleFormLogic.canSaveEvent("x", "不重复", emptySet(), false, "byTime", "bad", "10:00"))
        assertTrue(ScheduleFormLogic.canSaveEvent("x", "不重复", emptySet(), true, "byTime", "bad", "10:00"))
        assertTrue(ScheduleFormLogic.canSaveEvent("x", "不重复", emptySet(), false, "byTime", "9:05", "10:30"))
    }

    @Test
    fun canSaveTaskRequiresTitleAndCustomWeeksWhenNeeded() {
        assertFalse(ScheduleFormLogic.canSaveTask("", "不重复", emptySet()))
        assertTrue(ScheduleFormLogic.canSaveTask("待办", "不重复", emptySet()))
        assertFalse(ScheduleFormLogic.canSaveTask("待办", "按周次重复", emptySet()))
        assertTrue(ScheduleFormLogic.canSaveTask("待办", "按周次重复", setOf(1, 2)))
    }

    @Test
    fun clockNormalizationMatchesMacFormatting() {
        assertEquals("09:05", ScheduleFormLogic.normalizeClock("9:05"))
        assertEquals(545, ScheduleFormLogic.clockMinutes("09:05"))
        assertNull(ScheduleFormLogic.normalizeClock("24:00"))
        assertNull(ScheduleFormLogic.clockMinutes("10"))
    }

    @Test
    fun effectiveDueClampsToStartDateAndDatesDefaultThreeMonths() {
        assertEquals("2026-12-21 18:00", ScheduleFormLogic.effectiveDueDateTime("2026-12-21", "2026-12-21 18:00"))
        assertEquals("2026-12-22 00:00", ScheduleFormLogic.effectiveDueDateTime("2026-12-22", "2026-12-20 18:00"))
        assertEquals("2026-12-21 09:00", ScheduleFormLogic.effectiveDueDateTime("2026-12-20", "2026-12-21 09:00"))

        val cal = Calendar.getInstance().apply {
            set(2026, Calendar.NOVEMBER, 21, 10, 30, 0)
            set(Calendar.MILLISECOND, 0)
        }
        assertEquals("2027-02-21", ScheduleFormLogic.defaultEndRepeatUntil(cal.timeInMillis))
        assertEquals("2026-11-21 14:30", ScheduleFormLogic.defaultDueDateTime(cal.timeInMillis, 4))
    }

    @Test
    fun maxDateComparesCalendarDates() {
        assertEquals("2026-12-25", ScheduleFormLogic.maxDate("2026-12-25", "2026-12-20"))
        assertEquals("2026-12-20", ScheduleFormLogic.maxDate("2026/12/18", "2026-12-20"))
    }

    @Test
    fun sectionRangeLabelsMatchMacScheduleDisplayFormatters() {
        assertEquals("第1-2节", ScheduleFormLogic.sectionRangeLabel(1, 2))
        assertEquals("第5节", ScheduleFormLogic.sectionRangeLabel(5, 5))
        assertEquals("第 1-2 节", ScheduleFormLogic.sectionRangeLabel(1, 2, spaced = true))
        assertEquals("第 5 节", ScheduleFormLogic.sectionRangeLabel(5, 5, spaced = true))
    }

    @Test
    fun recurrenceDisplayLabelsMatchMacScheduleDisplayFormatters() {
        assertEquals("每天", ScheduleFormLogic.recurrenceDisplayLabel("daily"))
        assertEquals("工作日", ScheduleFormLogic.recurrenceDisplayLabel("workday"))
        assertEquals("周末", ScheduleFormLogic.recurrenceDisplayLabel("weekends"))
        assertEquals("每两周", ScheduleFormLogic.recurrenceDisplayLabel("biweekly"))
        assertEquals("自定义日期", ScheduleFormLogic.recurrenceDisplayLabel("customDays"))
        assertEquals("自定义周次", ScheduleFormLogic.recurrenceDisplayLabel("customWeeks"))
        assertNull(ScheduleFormLogic.recurrenceDisplayLabel("none"))
        assertNull(ScheduleFormLogic.recurrenceDisplayLabel(null))
    }
}
