package org.classflow.data.local

import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.StudyTask
import org.classflow.data.model.WeekPatternType

/** Pure Kotlin ports of macOS `SyncEngine+Merge` rules shared by tests and FullSyncManager. */
object SyncMergeRules {
    private fun meta(value: String?): String = value?.trim()?.lowercase().orEmpty()

    fun canMergeOverlappingSchedules(a: CourseSchedule, b: CourseSchedule): Boolean {
        if (a.dayOfWeek != b.dayOfWeek) return false
        val sectionsOverlap = maxOf(a.startSection, b.startSection) <= minOf(a.endSection, b.endSection)
        if (!sectionsOverlap) return false
        val roomA = meta(a.classroom)
        val roomB = meta(b.classroom)
        if (roomA.isNotEmpty() && roomB.isNotEmpty() && roomA != roomB) return false
        val teacherA = meta(a.teacher)
        val teacherB = meta(b.teacher)
        if (teacherA.isNotEmpty() && teacherB.isNotEmpty() && teacherA != teacherB) return false
        if (meta(a.customStartTime) != meta(b.customStartTime) ||
            meta(a.customEndTime) != meta(b.customEndTime)
        ) return false
        val horizon = maxOf(
            60,
            a.endWeek,
            b.endWeek,
            a.customWeeks.maxOrNull() ?: 0,
            b.customWeeks.maxOrNull() ?: 0
        )
        val weeksA = WeekPatternRules.expandedWeeks(a.weekPattern, a.startWeek, a.endWeek, a.customWeeks, horizon)
        val weeksB = WeekPatternRules.expandedWeeks(b.weekPattern, b.startWeek, b.endWeek, b.customWeeks, horizon)
        if (weeksA.isEmpty() || weeksB.isEmpty() || weeksA.intersect(weeksB).isEmpty()) return false
        val sameSectionRange = a.startSection == b.startSection && a.endSection == b.endSection
        val sameWeekSet = weeksA == weeksB
        return sameSectionRange || sameWeekSet
    }

    fun mergedOverlappingSchedule(keeping: CourseSchedule, other: CourseSchedule): CourseSchedule {
        var merged = keeping.copy(
            startSection = minOf(keeping.startSection, other.startSection),
            endSection = maxOf(keeping.endSection, other.endSection)
        )
        if (meta(merged.classroom).isEmpty() && meta(other.classroom).isNotEmpty()) {
            merged = merged.copy(classroom = other.classroom)
        }
        if (meta(merged.teacher).isEmpty() && meta(other.teacher).isNotEmpty()) {
            merged = merged.copy(teacher = other.teacher)
        }
        val horizon = maxOf(
            60,
            keeping.endWeek,
            other.endWeek,
            keeping.customWeeks.maxOrNull() ?: 0,
            other.customWeeks.maxOrNull() ?: 0
        )
        val weeks = WeekPatternRules.expandedWeeks(
            keeping.weekPattern, keeping.startWeek, keeping.endWeek, keeping.customWeeks, horizon
        ) + WeekPatternRules.expandedWeeks(
            other.weekPattern, other.startWeek, other.endWeek, other.customWeeks, horizon
        )
        val canonical = WeekPatternRules.canonicalize(weeks)
        return merged.copy(
            weekPattern = canonical.type,
            startWeek = canonical.startWeek,
            endWeek = canonical.endWeek,
            customWeeks = canonical.customWeeks
        )
    }

    fun mergeCourseSchedules(
        localScheds: List<CourseSchedule>,
        peerScheds: List<CourseSchedule>,
        tombstoneIdsLower: Set<String>
    ): List<CourseSchedule> {
        val result = localScheds.filterNot { it.id.lowercase() in tombstoneIdsLower }.toMutableList()
        for (ps in peerScheds) {
            if (ps.id.lowercase() in tombstoneIdsLower) continue
            val exactIdx = result.indexOfFirst { it.id.equals(ps.id, ignoreCase = true) }
            if (exactIdx >= 0) {
                val local = result[exactIdx]
                var updated = ps.copy(
                    id = local.id,
                    classroom = if (ps.classroom.isNullOrBlank()) local.classroom else ps.classroom,
                    teacher = if (ps.teacher.isNullOrBlank()) local.teacher else ps.teacher
                )
                if (ps.weekPattern == WeekPatternType.CUSTOM && ps.customWeeks.isEmpty()) {
                    updated = updated.copy(
                        weekPattern = local.weekPattern,
                        customWeeks = local.customWeeks,
                        startWeek = local.startWeek,
                        endWeek = local.endWeek
                    )
                }
                result[exactIdx] = updated
                continue
            }
            val overlapIdx = result.indexOfFirst { canMergeOverlappingSchedules(it, ps) }
            if (overlapIdx >= 0) {
                result[overlapIdx] = mergedOverlappingSchedule(result[overlapIdx], ps)
            } else {
                result.add(ps)
            }
        }
        return result
    }

    fun mergeTask(
        local: StudyTask,
        peer: StudyTask,
        resolvedSemesterId: String?,
        byTitle: Boolean
    ): StudyTask {
        val localTS = local.updatedAt
        val peerTS = peer.updatedAt
        val peerIsPrimary: Boolean
        val strictTimestampWinner: Boolean
        if (localTS != null && peerTS != null && localTS != peerTS) {
            peerIsPrimary = peerTS > localTS
            strictTimestampWinner = true
        } else if ((localTS != null) != (peerTS != null)) {
            peerIsPrimary = peerTS != null
            strictTimestampWinner = false
        } else {
            strictTimestampWinner = false
            peerIsPrimary = when {
                byTitle -> false
                localTS == null && peerTS == null -> true
                else -> {
                    val localKey = listOf(
                        local.title, local.notes.orEmpty(), local.dueDate.orEmpty(),
                        TaskRecurrence.normalizePriority(local.priority), local.frequency
                    )
                    val peerKey = listOf(
                        peer.title, peer.notes.orEmpty(), peer.dueDate.orEmpty(),
                        TaskRecurrence.normalizePriority(peer.priority), peer.frequency
                    )
                    val cmp = compareKeys(localKey, peerKey)
                    if (cmp == 0) true else cmp < 0
                }
            }
        }
        val primary = if (peerIsPrimary) peer else local
        val secondary = if (peerIsPrimary) local else peer

        fun mergeOptional(p: String?, s: String?): String? {
            if (strictTimestampWinner) return p
            return p?.takeIf { it.isNotBlank() } ?: s
        }

        val mergedUpdatedAt = if (localTS != null && peerTS != null) maxOf(localTS, peerTS) else localTS ?: peerTS
        val mergedCreatedAt = when {
            local.createdAt != null && peer.createdAt != null -> minOf(local.createdAt, peer.createdAt)
            else -> local.createdAt ?: peer.createdAt
        }
        val mergedCompleted = local.isCompleted || peer.isCompleted
        val mergedCompletedAt = when {
            !mergedCompleted -> null
            local.completedAt != null && peer.completedAt != null -> minOf(local.completedAt, peer.completedAt)
            else -> local.completedAt ?: peer.completedAt
        }
        var merged = local.copy(
            semesterId = resolvedSemesterId ?: local.semesterId,
            completedMinutes = maxOf(local.completedMinutes, peer.completedMinutes),
            completedPomodoros = maxOf(local.completedPomodoros, peer.completedPomodoros),
            isCompleted = mergedCompleted,
            completedAt = mergedCompletedAt,
            createdAt = mergedCreatedAt,
            updatedAt = mergedUpdatedAt,
            title = primary.title.trim().ifEmpty { secondary.title },
            notes = mergeOptional(primary.notes, secondary.notes),
            startDate = mergeOptional(primary.startDate, secondary.startDate),
            dueDate = mergeOptional(primary.dueDate, secondary.dueDate)
        )

        if (strictTimestampWinner) {
            merged = merged.copy(courseId = primary.courseId, courseName = primary.courseName)
        } else {
            val primaryHasBinding = primary.courseId != null || !primary.courseName.isNullOrBlank()
            val secondaryHasBinding = secondary.courseId != null || !secondary.courseName.isNullOrBlank()
            val chosen = if (primaryHasBinding) primary else if (secondaryHasBinding) secondary else primary
            val other = if (primaryHasBinding) secondary else if (secondaryHasBinding) primary else secondary
            var courseId = chosen.courseId
            var courseName = chosen.courseName
            val chosenName = chosen.courseName?.trim().orEmpty()
            val otherName = other.courseName?.trim().orEmpty()
            if (courseId == null && chosenName.isNotEmpty() && other.courseId != null &&
                otherName.isNotEmpty() && otherName.equals(chosenName, ignoreCase = true)
            ) {
                courseId = other.courseId
            } else if (chosenName.isEmpty() && chosen.courseId != null &&
                other.courseId == chosen.courseId && otherName.isNotEmpty()
            ) {
                courseName = other.courseName
            }
            merged = merged.copy(courseId = courseId, courseName = courseName)
        }

        val mergedPriority = if (strictTimestampWinner) {
            primary.priority
        } else {
            when {
                TaskRecurrence.normalizePriority(primary.priority) != "medium" -> primary.priority
                TaskRecurrence.normalizePriority(secondary.priority) != "medium" -> secondary.priority
                else -> "medium"
            }
        }
        val primaryTarget = primary.targetMinutes
        val secondaryTarget = secondary.targetMinutes
        val mergedTarget = if (strictTimestampWinner) primaryTarget else primaryTarget ?: secondaryTarget
        val mergedEstimated = if (strictTimestampWinner) {
            maxOf(1, primary.resolvedEstimatedPomodoros)
        } else if (primaryTarget != null) {
            if (primaryTarget > 0) maxOf(1, (primaryTarget + 24) / 25) else maxOf(1, primary.resolvedEstimatedPomodoros)
        } else if (secondaryTarget != null) {
            if (secondaryTarget > 0) maxOf(1, (secondaryTarget + 24) / 25) else maxOf(1, secondary.resolvedEstimatedPomodoros)
        } else if (primary.resolvedEstimatedPomodoros != 2) {
            maxOf(1, primary.resolvedEstimatedPomodoros)
        } else if (secondary.resolvedEstimatedPomodoros != 2) {
            maxOf(1, secondary.resolvedEstimatedPomodoros)
        } else {
            maxOf(1, primary.resolvedEstimatedPomodoros)
        }

        val recSource = if (strictTimestampWinner) primary else {
            val primaryHasRec = TaskRecurrence.normalizeFrequency(primary.frequency) != "none"
            val secondaryHasRec = TaskRecurrence.normalizeFrequency(secondary.frequency) != "none"
            if (primaryHasRec) primary else if (secondaryHasRec) secondary else primary
        }
        merged = merged.copy(
            priority = TaskRecurrence.normalizePriority(mergedPriority),
            targetMinutes = mergedTarget,
            estimatedPomodoros = mergedEstimated,
            frequency = recSource.frequency,
            customDaysOfWeek = recSource.customDaysOfWeek,
            customWeeks = recSource.customWeeks,
            endRepeatType = TaskRecurrence.normalizeEndRepeatType(recSource.endRepeatType),
            endRepeatUntil = recSource.endRepeatUntil,
            endRepeatCount = recSource.endRepeatCount
        )
        return TaskRecurrence.normalizeTask(merged)
    }

    private fun compareKeys(a: List<String>, b: List<String>): Int {
        for (i in a.indices) {
            val cmp = a[i].compareTo(b[i])
            if (cmp != 0) return cmp
        }
        return 0
    }
}
