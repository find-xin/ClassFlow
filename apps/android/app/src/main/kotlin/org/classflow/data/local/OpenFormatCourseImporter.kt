package org.classflow.data.local

import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.SectionTime
import org.classflow.data.model.WeekPatternType
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.util.UUID

/**
 * Kotlin port of macOS OpenFormatCourseImporter: AISchedule (小爱课程表), WakeUp
 * open JSON objects and plain course arrays, with safe day/section clamping and
 * grouping of multiple slots into one course.
 */
object OpenFormatCourseImporter {
    data class ImportResult(
        val courses: List<Course>,
        val parsedSections: List<SectionTime>?,
        val detectedFormat: String
    )

    private val pastelColors = listOf("#5B7FB5", "#56A3A6", "#E37B75", "#8E7DBE", "#E8A87C", "#7BB38E", "#C38D9E", "#457B9D")

    fun parse(jsonString: String, semesterId: String): ImportResult {
        val value = try {
            JSONTokener(jsonString).nextValue()
        } catch (e: Exception) {
            throw IllegalArgumentException("无法解析输入的 JSON：${e.message}")
        }
        if (value is JSONObject) {
            val courseInfos = value.optJSONArray("courseInfos")
            if (courseInfos != null) {
                val sections = parseAIScheduleSectionTimes(value.optJSONArray("sectionTimes"))
                return ImportResult(
                    courses = parseAIScheduleCourses(courseInfos, semesterId),
                    parsedSections = sections,
                    detectedFormat = "AISchedule (小爱课程表规范)"
                )
            }
            val courses = value.optJSONArray("courses")
            if (courses != null) {
                return ImportResult(
                    courses = parseWakeUpCourses(courses, semesterId),
                    parsedSections = null,
                    detectedFormat = "WakeUp 课程表规范"
                )
            }
        } else if (value is JSONArray) {
            val first = value.optJSONObject(0)
            val isAiSchedule = first?.has("position") == true || first?.has("sections") == true
            return ImportResult(
                courses = if (isAiSchedule) parseAIScheduleCourses(value, semesterId) else parseWakeUpCourses(value, semesterId),
                parsedSections = null,
                detectedFormat = if (isAiSchedule) "AISchedule 课程列表" else "WakeUp 课程列表"
            )
        }
        throw IllegalArgumentException("未识别出兼容的 AISchedule 或 WakeUp 课程表数据结构")
    }

    private data class DraftSlot(
        val schedule: CourseSchedule,
        val teacher: String?,
        val color: String?,
        val credit: Double?
    )

    private fun parseAIScheduleSectionTimes(array: JSONArray?): List<SectionTime>? {
        if (array == null || array.length() == 0) return null
        val result = mutableListOf<SectionTime>()
        for (i in 0 until array.length()) {
            val item = array.optJSONObject(i) ?: continue
            val section = item.optInt("section", i + 1).coerceIn(1, 60)
            val start = item.optString("startTime").ifBlank { item.optString("start") }
            val end = item.optString("endTime").ifBlank { item.optString("end") }
            if (start.isNotBlank() && end.isNotBlank()) {
                result.add(SectionTime(section, start, end))
            }
        }
        return result.sortedBy { it.section }.distinctBy { it.section }.ifEmpty { null }
    }

    private fun parseAIScheduleCourses(array: JSONArray, semesterId: String): List<Course> {
        val draftsByName = LinkedHashMap<String, MutableList<DraftSlot>>()
        for (idx in 0 until array.length()) {
            val item = array.optJSONObject(idx) ?: continue
            val name = item.optString("name").trim()
            if (name.isEmpty()) continue
            val teacher = item.optString("teacher").trim().ifEmpty { null }
            val room = item.optString("position").ifBlank { item.optString("room") }.trim().ifEmpty { null }
            val day = item.optInt("day", item.optInt("dayOfWeek", 1)).coerceIn(1, 7)
            val credit = parseCredit(item)
            var startSec = 1
            var endSec = 2
            val secArray = item.optJSONArray("sections")
            if (secArray != null && secArray.length() > 0) {
                val first = secArray.optJSONObject(0)
                if (first != null) {
                    startSec = first.optInt("section", 1)
                    endSec = secArray.optJSONObject(secArray.length() - 1)?.optInt("section", startSec) ?: startSec
                } else {
                    startSec = secArray.optInt(0, 1)
                    endSec = secArray.optInt(secArray.length() - 1, startSec)
                }
            } else if (item.has("startSection")) {
                startSec = item.optInt("startSection", 1)
                endSec = item.optInt("endSection", startSec)
            }
            val safeStart = startSec.coerceIn(1, 60)
            val safeEnd = endSec.coerceIn(safeStart, 60)
            val weeks = parseIntList(item.optJSONArray("weeks"))
            val color = item.optString("color").trim().ifEmpty { null } ?: pastelColors[idx % pastelColors.size]
            val schedule = CourseSchedule(
                id = UUID.randomUUID().toString(),
                dayOfWeek = day,
                startSection = safeStart,
                endSection = safeEnd,
                classroom = room,
                teacher = teacher,
                weekPattern = WeekPatternType.ALL,
                startWeek = 1,
                endWeek = 30
            ).withWeeks(weeks)
            draftsByName.getOrPut(name) { mutableListOf() }.add(DraftSlot(schedule, teacher, color, credit))
        }
        return toCourses(draftsByName, semesterId)
    }

    private fun parseWakeUpCourses(array: JSONArray, semesterId: String): List<Course> {
        val draftsByName = LinkedHashMap<String, MutableList<DraftSlot>>()
        for (idx in 0 until array.length()) {
            val item = array.optJSONObject(idx) ?: continue
            val name = item.optString("name").trim()
            if (name.isEmpty()) continue
            val teacher = item.optString("teacher").trim().ifEmpty { null }
            val room = item.optString("room").ifBlank { item.optString("position") }.trim().ifEmpty { null }
            val day = item.optInt("day", 1).coerceIn(1, 7)
            val start = item.optInt("start", 1).coerceIn(1, 60)
            val step = item.optInt("step", 1).coerceAtLeast(1)
            val endSec = (start + step - 1).coerceIn(start, 60)
            val credit = parseCredit(item)
            val weeks = parseIntList(item.optJSONArray("weeks"))
            val color = item.optString("color").trim().ifEmpty { null } ?: pastelColors[idx % pastelColors.size]
            val schedule = CourseSchedule(
                id = UUID.randomUUID().toString(),
                dayOfWeek = day,
                startSection = start,
                endSection = endSec,
                classroom = room,
                teacher = teacher,
                weekPattern = WeekPatternType.ALL,
                startWeek = 1,
                endWeek = 30
            ).withWeeks(weeks)
            draftsByName.getOrPut(name) { mutableListOf() }.add(DraftSlot(schedule, teacher, color, credit))
        }
        return toCourses(draftsByName, semesterId)
    }

    private fun toCourses(draftsByName: Map<String, List<DraftSlot>>, semesterId: String): List<Course> =
        draftsByName.map { (name, drafts) ->
            val courseId = UUID.randomUUID().toString()
            val schedules = drafts.map { draft ->
                draft.schedule.copy(id = UUID.randomUUID().toString(), courseId = courseId)
            }
            Course(
                id = courseId,
                semesterId = semesterId,
                name = name,
                teacher = drafts.firstNotNullOfOrNull { it.teacher },
                credit = drafts.firstNotNullOfOrNull { it.credit },
                color = drafts.firstNotNullOfOrNull { it.color } ?: pastelColors.first(),
                schedules = schedules
            )
        }

    private fun CourseSchedule.withWeeks(weeks: List<Int>): CourseSchedule {
        if (weeks.isEmpty()) return this
        val pattern = WeekPatternRules.canonicalize(weeks)
        return copy(
            weekPattern = pattern.type,
            customWeeks = pattern.customWeeks,
            startWeek = pattern.startWeek,
            endWeek = pattern.endWeek
        )
    }

    private fun parseIntList(array: JSONArray?): List<Int> {
        if (array == null) return emptyList()
        val result = mutableListOf<Int>()
        for (i in 0 until array.length()) {
            val value = array.optInt(i, -1)
            if (value in 1..60) result.add(value)
        }
        return result.distinct().sorted()
    }

    private fun parseCredit(item: JSONObject): Double? {
        if (!item.has("credit") || item.isNull("credit")) return null
        return when (val raw = item.opt("credit")) {
            is Number -> raw.toDouble()
            is String -> raw.trim().toDoubleOrNull()
            else -> null
        }
    }
}
