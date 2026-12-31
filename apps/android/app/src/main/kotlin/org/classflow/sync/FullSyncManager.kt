package org.classflow.sync

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.classflow.data.model.*
import org.classflow.data.local.SyncMergeRules
import org.classflow.data.local.CourseDataManager
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

/**
 * Data bundle capturing 100% of the application state across all modules:
 * - Timetable courses & schedules
 * - Calendar events & Agenda schedules (早晚/全天日程)
 * - Reminders & Checklist ToDos (待办事项清单)
 * - Study focus tasks & timer records (自习任务与专注历史打卡)
 * - User appearance, timetable, and sync configurations
 */
data class FullSyncBundle(
    val version: Int = 1,
    val timestamp: Long = System.currentTimeMillis(),
    val deviceId: String = UUID.randomUUID().toString(),
    val courses: List<Course> = emptyList(),
    val schedules: List<CalendarEvent> = emptyList(),
    val todos: List<CalendarEvent> = emptyList(),
    val studyTasks: List<StudyTask> = emptyList(),
    val focusRecords: List<FocusRecord> = emptyList(),
    val timetableProfiles: List<TimetableProfile> = emptyList(),
    val settings: AppSettings = AppSettings()
)

/**
 * Full-scale Multi-Module Cloud Synchronization Manager:
 * Synchronizes all courses, schedules, todos, study tasks, focus records, and settings.
 * Supports configurable sync intervals (Manual, On Launch, 15m, 30m, 1h, 6h, Daily).
 */
object FullSyncManager {
    const val SYNC_FILE_NAME = "classflow_full_sync.json"

    var lastSyncTimestamp: Long = 0L
    var lastSyncStatus: String = "尚未同步"
    private val syncMutex = kotlinx.coroutines.sync.Mutex()

    private fun isValidPeerId(peerId: String): Boolean =
        peerId.isNotBlank() && peerId.length <= 128 && peerId != "." && peerId != ".." &&
            peerId.all { it.isLetterOrDigit() || it == '-' || it == '_' || it == '.' }

    private fun safeSnapshotRelPath(raw: String?): String {
        val candidate = raw?.trim().orEmpty()
        if (candidate.isEmpty() || !candidate.startsWith("snapshots/") || '\\' in candidate || ".." in candidate) {
            return "snapshots/snapshot.json"
        }
        val parts = candidate.split('/')
        if (parts.any { it.isEmpty() || it == "." || it == ".." }) {
            return "snapshots/snapshot.json"
        }
        return candidate
    }

    /**
     * Serializes FullSyncBundle to JSON String.
     */
    fun serializeBundle(bundle: FullSyncBundle): String {
        val root = JSONObject()
        root.put("version", bundle.version)
        root.put("timestamp", bundle.timestamp)
        root.put("deviceId", bundle.deviceId)

        // Courses
        val coursesArr = JSONArray()
        bundle.courses.forEach { c ->
            val cObj = JSONObject()
            cObj.put("id", c.id)
            cObj.put("semesterId", c.semesterId)
            cObj.put("name", c.name)
            cObj.put("teacher", c.teacher ?: "")
            if (c.credit != null) cObj.put("credit", c.credit)
            cObj.put("color", c.color)
            cObj.put("notes", c.notes ?: "")

            val schedArr = JSONArray()
            c.schedules.forEach { s ->
                val sObj = JSONObject()
                sObj.put("id", s.id)
                sObj.put("courseId", s.courseId ?: c.id)
                sObj.put("dayOfWeek", s.dayOfWeek)
                sObj.put("startSection", s.startSection)
                sObj.put("endSection", s.endSection)
                sObj.put("classroom", s.classroom ?: "")
                sObj.put("teacher", s.teacher ?: "")
                sObj.put("weekPattern", s.weekPattern.name)
                val weeksArr = JSONArray()
                s.customWeeks.forEach { weeksArr.put(it) }
                sObj.put("customWeeks", weeksArr)
                sObj.put("startWeek", s.startWeek)
                sObj.put("endWeek", s.endWeek)
                if (s.customStartTime != null) sObj.put("customStartTime", s.customStartTime)
                if (s.customEndTime != null) sObj.put("customEndTime", s.customEndTime)
                schedArr.put(sObj)
            }
            cObj.put("schedules", schedArr)
            coursesArr.put(cObj)
        }
        root.put("courses", coursesArr)

        root.put("schedules", JSONArray(CourseDataManager.serializeSchedules(bundle.schedules)))
        root.put("todos", JSONArray(CourseDataManager.serializeSchedules(bundle.todos)))
        root.put("studyTasks", JSONArray(CourseDataManager.serializeStudyTasks(bundle.studyTasks)))
        root.put("timetableProfiles", JSONArray(CourseDataManager.serializeTimetableProfiles(bundle.timetableProfiles)))

        // Focus Records
        val recordsArr = JSONArray()
        bundle.focusRecords.forEach { fr ->
            val rObj = JSONObject()
            rObj.put("id", fr.id)
            if (fr.taskId != null) rObj.put("taskId", fr.taskId)
            rObj.put("taskTitle", fr.taskTitle)
            rObj.put("courseName", fr.courseName ?: "")
            rObj.put("focusMode", FocusRecord.normalizeFocusMode(fr.focusMode))
            rObj.put("durationMinutes", fr.durationMinutes)
            rObj.put("completedAt", fr.completedAt)
            rObj.put("tag", fr.tag.ifBlank { "日常自习" })
            recordsArr.put(rObj)
        }
        root.put("focusRecords", recordsArr)

        // Settings
        val setObj = JSONObject()
        setObj.put("themeMode", bundle.settings.themeMode)
        setObj.put("enableStudyModule", bundle.settings.enableStudyModule)
        setObj.put("showWeekends", bundle.settings.showWeekends)
        setObj.put("cardOpacity", bundle.settings.cardOpacity.toDouble())
        setObj.put("wallpaperPreset", bundle.settings.wallpaperPreset)
        setObj.put("syncInterval", bundle.settings.syncInterval)
        setObj.put("autoSyncEnabled", bundle.settings.autoSyncEnabled)
        setObj.put("syncOnStartup", bundle.settings.syncOnStartup)
        root.put("settings", setObj)

        return root.toString(2)
    }

    /**
     * Parses FullSyncBundle from JSON String.
     */
    fun deserializeBundle(jsonStr: String): FullSyncBundle {
        val root = JSONObject(jsonStr)
        val version = root.optInt("version", 1)
        val timestamp = root.optLong("timestamp", System.currentTimeMillis())
        val deviceId = root.optString("deviceId", UUID.randomUUID().toString())

        // Courses
        val courses = mutableListOf<Course>()
        val coursesArr = root.optJSONArray("courses")
        if (coursesArr != null) {
            for (i in 0 until coursesArr.length()) {
                val cObj = coursesArr.getJSONObject(i)
                val courseId = cObj.optString("id", "").ifBlank { UUID.randomUUID().toString() }
                val schedList = mutableListOf<CourseSchedule>()
                val schedArr = cObj.optJSONArray("schedules")
                if (schedArr != null) {
                    for (j in 0 until schedArr.length()) {
                        val sObj = schedArr.getJSONObject(j)
                        val customWeeks = mutableListOf<Int>()
                        val weeksArr = sObj.optJSONArray("customWeeks")
                        if (weeksArr != null) {
                            for (w in 0 until weeksArr.length()) {
                                val week = weeksArr.getInt(w)
                                if (week in 1..60) customWeeks.add(week)
                            }
                        }
                        val wpName = sObj.optString("weekPattern", "ALL").trim().uppercase()
                        val wp = try { WeekPatternType.valueOf(wpName) } catch (e: Exception) { WeekPatternType.ALL }
                        val startWeek = sObj.optInt("startWeek", 1).coerceIn(1, 60)
                        val endWeek = sObj.optInt("endWeek", 30).coerceIn(startWeek, 60)
                        val startSec = sObj.optInt("startSection", 1).coerceIn(1, 60)
                        val endSec = sObj.optInt("endSection", startSec + 1).coerceIn(startSec, 60)
                        fun optText(key: String): String? =
                            if (sObj.has(key) && !sObj.isNull(key)) sObj.optString(key).ifEmpty { null } else null
                        schedList.add(
                            CourseSchedule(
                                id = sObj.optString("id", "").ifBlank { UUID.randomUUID().toString() },
                                courseId = courseId,
                                dayOfWeek = sObj.optInt("dayOfWeek", 1).coerceIn(1, 7),
                                startSection = startSec,
                                endSection = endSec,
                                classroom = optText("classroom"),
                                teacher = optText("teacher"),
                                weekPattern = wp,
                                customWeeks = customWeeks.distinct().sorted(),
                                customStartTime = optText("customStartTime"),
                                customEndTime = optText("customEndTime"),
                                startWeek = startWeek,
                                endWeek = endWeek
                            )
                        )
                    }
                }
                courses.add(
                    Course(
                        id = courseId,
                        semesterId = cObj.optString("semesterId", "sem_1"),
                        name = if (cObj.has("name") && !cObj.isNull("name")) cObj.optString("name").ifEmpty { "未命名课程" } else "未命名课程",
                        teacher = if (cObj.has("teacher") && !cObj.isNull("teacher")) cObj.optString("teacher").ifEmpty { null } else null,
                        credit = if (cObj.has("credit") && !cObj.isNull("credit")) {
                            val num = cObj.optDouble("credit")
                            if (num.isNaN()) null else num
                        } else null,
                        color = cObj.optString("color", "#4F46E5"),
                        notes = if (cObj.has("notes") && !cObj.isNull("notes")) cObj.optString("notes").ifEmpty { null } else null,
                        schedules = schedList
                    )
                )
            }
        }

        val schedules = CourseDataManager.deserializeSchedules(root.optJSONArray("schedules")?.toString() ?: "[]")
        val todos = CourseDataManager.deserializeSchedules(root.optJSONArray("todos")?.toString() ?: "[]").map { it.copy(isTask = true) }
        val studyTasks = CourseDataManager.deserializeStudyTasks(root.optJSONArray("studyTasks")?.toString() ?: "[]")
        val timetableProfiles = CourseDataManager.deserializeTimetableProfiles(
            root.optJSONArray("timetableProfiles")?.toString() ?: "[]"
        )

        // Focus Records
        val focusRecords = mutableListOf<FocusRecord>()
        val recArr = root.optJSONArray("focusRecords")
        if (recArr != null) {
            for (i in 0 until recArr.length()) {
                val rObj = recArr.getJSONObject(i)
                focusRecords.add(
                    FocusRecord(
                        id = rObj.optString("id", UUID.randomUUID().toString()),
                        taskTitle = rObj.optString("taskTitle", "专注记录"),
                        courseName = rObj.optString("courseName").ifEmpty { null },
                        durationMinutes = rObj.optInt("durationMinutes", 25),
                        completedAt = rObj.optString("completedAt", ""),
                        taskId = rObj.optString("taskId").takeIf { it.isNotBlank() },
                        focusMode = FocusRecord.normalizeFocusMode(rObj.optString("focusMode", "番茄钟")),
                        tag = rObj.optString("tag", "日常自习").ifBlank { "日常自习" }
                    )
                )
            }
        }

        // Settings
        val setObj = root.optJSONObject("settings")
        val settings = if (setObj != null) {
            AppSettings(
                themeMode = setObj.optString("themeMode", "system"),
                enableStudyModule = setObj.optBoolean("enableStudyModule", true),
                showWeekends = setObj.optBoolean("showWeekends", true),
                cardOpacity = setObj.optDouble("cardOpacity", 0.88).toFloat(),
                wallpaperPreset = setObj.optString("wallpaperPreset", "default"),
                syncInterval = setObj.optString("syncInterval", "manual"),
                autoSyncEnabled = setObj.optBoolean("autoSyncEnabled", false),
                syncOnStartup = setObj.optBoolean("syncOnStartup", false)
            )
        } else AppSettings()

        return FullSyncBundle(
            version = version,
            timestamp = timestamp,
            deviceId = deviceId,
            courses = courses,
            schedules = schedules,
            todos = todos,
            studyTasks = studyTasks,
            focusRecords = focusRecords,
            timetableProfiles = timetableProfiles,
            settings = settings
        )
    }

    /**
     * Executes bidirectional sync with WebDAV.
     * Uploads local bundle if newer or downloads remote bundle if remote is newer.
     */
    suspend fun syncWithWebDAV(
        provider: WebDAVStorageProvider,
        localBundle: FullSyncBundle
    ): Result<FullSyncBundle?> = withContext(Dispatchers.IO) {
        try {
            // 1. Download existing remote file
            val downloadRes = provider.downloadFile(SYNC_FILE_NAME)
            val remoteJson = downloadRes.getOrNull()

            val remoteBundle = if (remoteJson != null) {
                try {
                    deserializeBundle(String(remoteJson, Charsets.UTF_8))
                } catch (e: Exception) {
                    null
                }
            } else null

            if (remoteBundle != null && remoteBundle.timestamp > localBundle.timestamp) {
                // Remote is newer: adopt remote bundle
                lastSyncTimestamp = System.currentTimeMillis()
                val df = SimpleDateFormat("HH:mm:ss", Locale.getDefault())
                lastSyncStatus = "已从云端恢复 (${df.format(Date(lastSyncTimestamp))})"
                Result.success(remoteBundle)
            } else {
                // Local is newer or remote does not exist: upload local bundle
                val jsonPayload = serializeBundle(localBundle)
                val uploadRes = provider.uploadFile(SYNC_FILE_NAME, jsonPayload.toByteArray(Charsets.UTF_8))
                if (uploadRes.isSuccess) {
                    lastSyncTimestamp = System.currentTimeMillis()
                    val df = SimpleDateFormat("HH:mm:ss", Locale.getDefault())
                    lastSyncStatus = "已同步到云端 (${df.format(Date(lastSyncTimestamp))})"
                    Result.success(null) // Local remains authorative
                } else {
                    val err = uploadRes.exceptionOrNull()?.message ?: "上传失败"
                    lastSyncStatus = "同步失败: $err"
                    Result.failure(Exception(err))
                }
            }
        } catch (e: Exception) {
            lastSyncStatus = "同步异常: ${e.message}"
            Result.failure(e)
        }
    }

    internal fun mergePeerSnapshot(
        peerSnapJson: JSONObject,
        localCourses: MutableList<Course>,
        localSchedules: MutableList<CalendarEvent>,
        localExceptions: MutableList<ScheduleException>,
        localSemesters: MutableList<Semester>,
        localFocusRecords: MutableList<FocusRecord>,
        localStudyTasks: MutableList<StudyTask>,
        localTombstones: MutableList<SyncTombstone>,
        localTimetableProfiles: MutableList<TimetableProfile>
    ): Int {
        var downloadedCount = 0

        // 1. Ingest peer tombstones first (with GC)
        val peerTombstonesArr = peerSnapJson.optJSONArray("tombstones")
        if (peerTombstonesArr != null) {
            val peerTombstones = org.classflow.data.local.CourseDataManager.deserializeTombstones(peerTombstonesArr.toString())
            val validPeerTombstones = org.classflow.data.local.CourseDataManager.garbageCollectTombstones(peerTombstones)
            for (pt in validPeerTombstones) {
                val existing = localTombstones.find { it.entityId.equals(pt.entityId, ignoreCase = true) }
                if (existing == null) {
                    localTombstones.add(pt)
                } else if (pt.deletedAt > existing.deletedAt) {
                    localTombstones.remove(existing)
                    localTombstones.add(pt)
                }
            }
        }
        val gcedTombstones = org.classflow.data.local.CourseDataManager.garbageCollectTombstones(localTombstones)
        localTombstones.clear()
        localTombstones.addAll(gcedTombstones)

        val peerCoursesArr = peerSnapJson.optJSONArray("courses")
        val peerCourses = if (peerCoursesArr != null) org.classflow.data.local.CourseDataManager.deserializeCourses(peerCoursesArr.toString()) else emptyList()
        val peerSchedulesArr = peerSnapJson.optJSONArray("calendarEvents") ?: peerSnapJson.optJSONArray("schedules")
        val peerScheds = if (peerSchedulesArr != null) org.classflow.data.local.CourseDataManager.deserializeSchedules(peerSchedulesArr.toString()) else emptyList()

        val peerTaskArr = peerSnapJson.optJSONArray("pomodoroTasks") ?: peerSnapJson.optJSONArray("studyTasks")
        val peerTasks = if (peerTaskArr != null) org.classflow.data.local.CourseDataManager.deserializeStudyTasks(peerTaskArr.toString()) else emptyList()

        val tombstoneIds = localTombstones.flatMap { tombstone ->
            val uuid = runCatching { UUID.fromString(tombstone.entityId).toString() }.getOrNull()
            if (uuid == null) listOf(tombstone.entityId, tombstone.entityId.lowercase())
            else listOf(uuid.lowercase(), uuid.uppercase())
        }.toSet()
        val tombstoneIdsLower = tombstoneIds.map { it.lowercase() }.toSet()

        // 2. Purge local entities that match tombstones
        localCourses.removeAll { it.id.lowercase() in tombstoneIdsLower }
        for (i in localCourses.indices) {
            val c = localCourses[i]
            val filteredScheds = c.schedules.filter { it.id.lowercase() !in tombstoneIdsLower }
            if (filteredScheds.size != c.schedules.size) {
                localCourses[i] = c.copy(schedules = filteredScheds)
            }
        }
        localSchedules.removeAll { it.id.lowercase() in tombstoneIdsLower }
        localExceptions.removeAll { it.id.lowercase() in tombstoneIdsLower || it.scheduleId.lowercase() in tombstoneIdsLower }
        localSemesters.removeAll { it.id.lowercase() in tombstoneIdsLower }
        localFocusRecords.removeAll { it.id.lowercase() in tombstoneIdsLower }
        localStudyTasks.removeAll { it.id.lowercase() in tombstoneIdsLower }
        localTimetableProfiles.removeAll { it.id.lowercase() in tombstoneIdsLower }

        // 3. Merge Semesters first to establish peer-to-local semesterId mapping (by id or by name)
        val semesterIdMapping = mutableMapOf<String, String>()
        val peerSemestersArr = peerSnapJson.optJSONArray("semesters")
        if (peerSemestersArr != null) {
            val peerSems = org.classflow.data.local.CourseDataManager.deserializeSemesters(peerSemestersArr.toString())
            for (pSem in peerSems) {
                if (pSem.id.lowercase() in tombstoneIdsLower) continue
                val trimmedName = pSem.name.trim()
                val existingById = localSemesters.indexOfFirst { it.id.equals(pSem.id, ignoreCase = true) }
                val existingByName = localSemesters.indexOfFirst { it.name.trim().equals(trimmedName, ignoreCase = true) }

                val defaultTimes = org.classflow.data.local.CourseDataManager.defaultSectionTimes()
                if (existingById >= 0) {
                    semesterIdMapping[pSem.id.lowercase()] = localSemesters[existingById].id
                    val cur = localSemesters[existingById]
                    val isCurDefault = cur.sections.isEmpty() || cur.sections == defaultTimes
                    val resolvedSections = if (pSem.sections.isNotEmpty() && (isCurDefault || pSem.sections != cur.sections)) pSem.sections else cur.sections
                    localSemesters[existingById] = cur.copy(
                        totalWeeks = maxOf(cur.totalWeeks, pSem.totalWeeks),
                        sections = resolvedSections
                    )
                } else if (existingByName >= 0) {
                    val cur = localSemesters[existingByName]
                    semesterIdMapping[pSem.id.lowercase()] = cur.id
                    val isCurDefault = cur.sections.isEmpty() || cur.sections == defaultTimes
                    val resolvedSections = if (pSem.sections.isNotEmpty() && (isCurDefault || pSem.sections != cur.sections)) pSem.sections else cur.sections
                    localSemesters[existingByName] = cur.copy(
                        totalWeeks = maxOf(cur.totalWeeks, pSem.totalWeeks),
                        sections = resolvedSections
                    )
                } else {
                    val finalSections = if (pSem.sections.isNotEmpty()) pSem.sections else defaultTimes
                    localSemesters.add(pSem.copy(sections = finalSections))
                    semesterIdMapping[pSem.id.lowercase()] = pSem.id
                }
            }
        }
        val defaultSemId = localSemesters.firstOrNull()?.id ?: ""

        // 4. Merge Courses
        for (pc in peerCourses) {
            if (pc.id.lowercase() in tombstoneIdsLower) continue
            val targetSemId = pc.semesterId?.let {
                semesterIdMapping[it.lowercase()]
                    ?: localSemesters.firstOrNull { s -> s.id.equals(it, true) }?.id
                    ?: defaultSemId
            } ?: defaultSemId
            val pcName = pc.name.trim()

            val existingById = localCourses.indexOfFirst { it.id.equals(pc.id, ignoreCase = true) }
            val existingByName = localCourses.indexOfFirst {
                (it.semesterId == targetSemId || (it.semesterId.isNullOrBlank() && targetSemId == defaultSemId)) && it.name.trim().equals(pcName, ignoreCase = true)
            }

            if (existingById >= 0) {
                val existing = localCourses[existingById]
                val mergedScheds = mergeCourseSchedules(existing.schedules, pc.schedules, tombstoneIdsLower)
                val merged = existing.copy(
                    semesterId = targetSemId,
                    name = pc.name.ifBlank { existing.name },
                    teacher = pc.teacher ?: existing.teacher,
                    credit = pc.credit ?: existing.credit,
                    color = pc.color.ifBlank { existing.color },
                    notes = pc.notes ?: existing.notes,
                    schedules = mergedScheds
                )
                if (merged != existing) {
                    localCourses[existingById] = merged
                }
            } else if (existingByName >= 0) {
                val existing = localCourses[existingByName]
                val mergedScheds = mergeCourseSchedules(existing.schedules, pc.schedules, tombstoneIdsLower)
                val merged = existing.copy(
                    teacher = if (existing.teacher.isNullOrBlank()) pc.teacher else existing.teacher,
                    credit = if (existing.credit == null || existing.credit <= 0.0) pc.credit else existing.credit,
                    notes = if (existing.notes.isNullOrBlank()) pc.notes else existing.notes,
                    schedules = mergedScheds
                )
                if (merged != existing) {
                    localCourses[existingByName] = merged
                }
            } else {
                val filteredScheds = pc.schedules.filter { it.id.lowercase() !in tombstoneIdsLower }
                localCourses.add(pc.copy(semesterId = targetSemId, schedules = filteredScheds))
                downloadedCount++
            }
        }

        val consolidatedCourses = org.classflow.data.local.CourseDataManager.consolidateCourses(localCourses).toList()
        localCourses.clear()
        localCourses.addAll(consolidatedCourses)

        // 5. Merge Schedules (Calendar Events)
        for (ps in peerScheds) {
            if (ps.id.lowercase() in tombstoneIdsLower) continue
            val targetSemId = ps.semesterId?.let {
                semesterIdMapping[it.lowercase()] ?: localSemesters.firstOrNull { s -> s.id.equals(it, true) }?.id ?: defaultSemId
            } ?: defaultSemId
            val existingById = localSchedules.indexOfFirst { it.id.equals(ps.id, true) }
            if (existingById >= 0) {
                val local = localSchedules[existingById]
                val peerHasReminderIntent = ps.reminderConfigured != null || ps.alertMinutes != null
                val merged = ps.copy(
                    semesterId = targetSemId,
                    alertMinutes = if (peerHasReminderIntent) ps.alertMinutes else local.alertMinutes,
                    reminderConfigured = if (peerHasReminderIntent) ps.reminderConfigured else local.reminderConfigured,
                    excludedDates = (local.excludedDates + ps.excludedDates).distinct().sorted()
                )
                if (merged != local) {
                    localSchedules[existingById] = merged
                }
            } else {
                localSchedules.add(ps.copy(semesterId = targetSemId))
                downloadedCount++
            }
        }

        val consolidatedScheds = org.classflow.data.local.CourseDataManager.consolidateCalendarEvents(localSchedules).toList()
        localSchedules.clear()
        localSchedules.addAll(consolidatedScheds)

        // 6. Merge Exceptions
        val peerExceptionsArr = peerSnapJson.optJSONArray("exceptions")
        if (peerExceptionsArr != null) {
            val peerExceptions = org.classflow.data.local.CourseDataManager.deserializeExceptions(peerExceptionsArr.toString())
            for (pe in peerExceptions) {
                if (pe.id.lowercase() in tombstoneIdsLower || pe.scheduleId.lowercase() in tombstoneIdsLower) continue
                if (localExceptions.none { it.id.equals(pe.id, ignoreCase = true) }) {
                    localExceptions.add(pe)
                    downloadedCount++
                }
            }
            val uniqueExceptions = localExceptions.distinctBy { it.id.lowercase() }
            if (uniqueExceptions.size != localExceptions.size) {
                localExceptions.clear()
                localExceptions.addAll(uniqueExceptions)
            }
        }

        // 7. Merge Focus Records
        val peerFocusArr = peerSnapJson.optJSONArray("pomodoroRecords") ?: peerSnapJson.optJSONArray("focusRecords")
        if (peerFocusArr != null) {
            val peerRecords = org.classflow.data.local.CourseDataManager.deserializeFocusRecords(peerFocusArr.toString())
            for (pr in peerRecords) {
                if (pr.id.lowercase() in tombstoneIdsLower) continue
                if (localFocusRecords.none { it.id.equals(pr.id, ignoreCase = true) }) {
                    localFocusRecords.add(pr)
                    downloadedCount++
                }
            }
            val uniqueRecords = localFocusRecords.distinctBy { it.id.lowercase() }
            if (uniqueRecords.size != localFocusRecords.size) {
                localFocusRecords.clear()
                localFocusRecords.addAll(uniqueRecords)
            }
        }

        // 8. Merge Study Tasks (field-level Build 61 merge with monotonic progress)
        for (pt in peerTasks) {
            if (pt.id.lowercase() in tombstoneIdsLower) continue
            val targetSemId = pt.semesterId?.let {
                semesterIdMapping[it.lowercase()]
                    ?: localSemesters.firstOrNull { sem -> sem.id.equals(it, true) }?.id
                    ?: it
            } ?: defaultSemId
            val ptTitle = pt.title.trim()

            val existingById = localStudyTasks.indexOfFirst { it.id.equals(pt.id, ignoreCase = true) }
            val existingByTitle = localStudyTasks.indexOfFirst {
                (it.semesterId == targetSemId || (it.semesterId.isNullOrBlank() && targetSemId == defaultSemId)) && it.title.trim() == ptTitle
            }

            if (existingById >= 0) {
                val cur = localStudyTasks[existingById]
                val merged = SyncMergeRules.mergeTask(cur, pt, targetSemId, byTitle = false)
                if (merged != cur) {
                    localStudyTasks[existingById] = merged
                }
            } else if (existingByTitle >= 0) {
                val cur = localStudyTasks[existingByTitle]
                val merged = SyncMergeRules.mergeTask(cur, pt, targetSemId, byTitle = true)
                if (merged != cur) {
                    localStudyTasks[existingByTitle] = merged
                }
            } else {
                localStudyTasks.add(pt.copy(semesterId = targetSemId))
                downloadedCount++
            }
        }

        // 9. Merge Timetable Profiles (peer wins on id conflict, matching course/schedule merge)
        val peerProfilesArr = peerSnapJson.optJSONArray("timetableProfiles")
        if (peerProfilesArr != null) {
            val peerProfiles = runCatching {
                org.classflow.data.local.CourseDataManager.deserializeTimetableProfiles(peerProfilesArr.toString())
            }.getOrElse { emptyList() }
            for (pp in peerProfiles) {
                if (pp.id.lowercase() in tombstoneIdsLower) continue
                val existingIdx = localTimetableProfiles.indexOfFirst { it.id.equals(pp.id, ignoreCase = true) }
                if (existingIdx >= 0) {
                    if (localTimetableProfiles[existingIdx] != pp) {
                        localTimetableProfiles[existingIdx] = pp
                        downloadedCount++
                    }
                } else {
                    localTimetableProfiles.add(pp)
                    downloadedCount++
                }
            }
        }

        return downloadedCount
    }

    private fun mergeCourseSchedules(
        localScheds: List<CourseSchedule>,
        peerScheds: List<CourseSchedule>,
        tombstoneIds: Set<String>
    ): List<CourseSchedule> = SyncMergeRules.mergeCourseSchedules(
        localScheds = localScheds,
        peerScheds = peerScheds,
        tombstoneIdsLower = tombstoneIds.map { it.lowercase() }.toSet()
    )

    private fun buildDeviceSnapshot(
        deviceId: String,
        sequence: Int,
        localCourses: List<Course>,
        localSchedules: List<CalendarEvent>,
        localExceptions: List<ScheduleException>,
        localSemesters: List<Semester>,
        localFocusRecords: List<FocusRecord>,
        localStudyTasks: List<StudyTask>,
        localTombstones: List<SyncTombstone>,
        localTimetableProfiles: List<TimetableProfile>
    ): JSONObject {
        val snapObj = JSONObject()
        snapObj.put("deviceId", deviceId)
        snapObj.put("sequence", sequence)
        snapObj.put("courses", JSONArray(CourseDataManager.serializeCourses(localCourses)))
        val schedsJson = JSONArray(CourseDataManager.serializeSchedules(localSchedules))
        snapObj.put("schedules", schedsJson)
        snapObj.put("calendarEvents", schedsJson)
        snapObj.put("exceptions", JSONArray(CourseDataManager.serializeExceptions(localExceptions)))
        snapObj.put("semesters", JSONArray(CourseDataManager.serializeSemesters(localSemesters)))
        val focusRecordsJson = JSONArray(CourseDataManager.serializeFocusRecords(localFocusRecords))
        snapObj.put("focusRecords", focusRecordsJson)
        snapObj.put("pomodoroRecords", focusRecordsJson)
        val studyTasksJson = JSONArray(CourseDataManager.serializeStudyTasks(localStudyTasks))
        snapObj.put("studyTasks", studyTasksJson)
        snapObj.put("pomodoroTasks", studyTasksJson)
        val gcedTombstones = CourseDataManager.garbageCollectTombstones(localTombstones)
        snapObj.put("tombstones", JSONArray(CourseDataManager.serializeTombstones(gcedTombstones)))
        snapObj.put("timetableProfiles", JSONArray(CourseDataManager.serializeTimetableProfiles(localTimetableProfiles)))
        return snapObj
    }

    private fun buildDeviceRevision(deviceId: String, sequence: Int, formatter: SimpleDateFormat): JSONObject =
        JSONObject().apply {
            put("opId", UUID.randomUUID().toString())
            put("deviceId", deviceId)
            put("sequence", sequence)
            put("timestamp", formatter.format(Date()))
            put("entityType", "snapshot")
            put("entityId", UUID.randomUUID().toString())
            put("action", "SYNC")
        }

    private fun buildDeviceManifest(
        deviceId: String,
        sequence: Int,
        revisionFile: String,
        formatter: SimpleDateFormat
    ): JSONObject = JSONObject().apply {
        put("schemaVersion", 1)
        put("deviceId", deviceId)
        put("deviceName", "Android Device (${android.os.Build.MODEL ?: "Phone"})")
        put("clientVersion", "2.0.1")
        put("lastUpdated", formatter.format(Date()))
        put("latestSequence", sequence)
        put("latestRevisionFile", revisionFile)
        put("snapshotFile", "snapshots/snapshot.json")
    }

    /**
     * Executes decentralized synchronization adhering to docs/SYNC_PROTOCOL.md.
     * Uses device-isolated paths (devices/{deviceId}/) and snapshot bootstrapping.
     */
    suspend fun executeFullSync(context: Context): Result<SyncResultSummary> = syncMutex.withLock {
        org.classflow.automation.AutomationGate.beginSync()
        try { executeFullSyncInternal(context) } finally { org.classflow.automation.AutomationGate.endSync() }
    }

    private suspend fun executeFullSyncInternal(context: Context): Result<SyncResultSummary> = withContext(Dispatchers.IO) {
        try {
            val creds = org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
            if (creds.providerType == "none") {
                return@withContext Result.failure(Exception("请先在设置中选择并配置云存储服务 (S3 / WebDAV)"))
            }

            val deviceId = org.classflow.data.local.SettingsManager.getOrCreateSyncDeviceId(context)
            val currentSeq = org.classflow.data.local.SettingsManager.getSyncSequence(context)
            val nextSeq = currentSeq + 1
            var finalSeq = nextSeq

            val prefsForSig = context.getSharedPreferences("classflow_courses_prefs", Context.MODE_PRIVATE)
            fun currentDataSignature(): String = listOf(
                "courses_json", "schedules_json", "semesters_json", "exceptions_json",
                "study_tasks_json", "focus_records_json", "tombstones_json", "timetable_profiles_json"
            ).joinToString("|") { key ->
                val value = prefsForSig.getString(key, "").orEmpty()
                "$key:${value.length}:${value.hashCode()}"
            }
            val initialSignature = currentDataSignature()

            val localCourses = org.classflow.data.local.CourseDataManager.loadCourses(context).toMutableList()
            val localSchedules = org.classflow.data.local.CourseDataManager.loadSchedules(context).toMutableList()
            val localSemesters = org.classflow.data.local.CourseDataManager.loadSemesters(context).toMutableList()
            val localExceptions = org.classflow.data.local.CourseDataManager.loadExceptions(context).toMutableList()
            val localFocusRecords = org.classflow.data.local.CourseDataManager.loadFocusRecords(context).toMutableList()
            val localStudyTasks = org.classflow.data.local.CourseDataManager.loadStudyTasks(context).toMutableList()
            val localTombstones = org.classflow.data.local.CourseDataManager.loadTombstones(context).toMutableList()
            val localTimetableProfiles = org.classflow.data.local.CourseDataManager.loadTimetableProfiles(context).toMutableList()

            var downloadedCount = 0
            var peersFound = 0
            val peerCursors = org.classflow.data.local.SettingsManager.loadPeerSyncSequences(context).toMutableMap()
            val cursorUpdates = mutableMapOf<String, Int>()
            var peerStateBaseline: List<Any>? = null
            var loadedSignature = initialSignature
            fun reloadLocalStateForPeerMerge() {
                localCourses.clear(); localCourses.addAll(org.classflow.data.local.CourseDataManager.loadCourses(context))
                localSchedules.clear(); localSchedules.addAll(org.classflow.data.local.CourseDataManager.loadSchedules(context))
                localSemesters.clear(); localSemesters.addAll(org.classflow.data.local.CourseDataManager.loadSemesters(context))
                localExceptions.clear(); localExceptions.addAll(org.classflow.data.local.CourseDataManager.loadExceptions(context))
                localFocusRecords.clear(); localFocusRecords.addAll(org.classflow.data.local.CourseDataManager.loadFocusRecords(context))
                localStudyTasks.clear(); localStudyTasks.addAll(org.classflow.data.local.CourseDataManager.loadStudyTasks(context))
                localTombstones.clear(); localTombstones.addAll(org.classflow.data.local.CourseDataManager.loadTombstones(context))
                localTimetableProfiles.clear(); localTimetableProfiles.addAll(org.classflow.data.local.CourseDataManager.loadTimetableProfiles(context))
                loadedSignature = currentDataSignature()
                peerStateBaseline = listOf(
                    localCourses.toList(), localSchedules.toList(), localExceptions.toList(), localSemesters.toList(),
                    localFocusRecords.toList(), localStudyTasks.toList(), localTombstones.toList(), localTimetableProfiles.toList()
                )
            }
            fun peerMergeChanged(): Boolean {
                val baseline = peerStateBaseline ?: return false
                val current = listOf(
                    localCourses.toList(), localSchedules.toList(), localExceptions.toList(), localSemesters.toList(),
                    localFocusRecords.toList(), localStudyTasks.toList(), localTombstones.toList(), localTimetableProfiles.toList()
                )
                return current != baseline
            }

            val isoDateFormatter = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }
            val revFileName = String.format("%06d_%s.json", nextSeq, UUID.randomUUID().toString())

            if (creds.providerType == "s3") {
                if (creds.s3Bucket.isBlank() || creds.s3AccessKey.isBlank() || creds.s3SecretKey.isBlank()) {
                    return@withContext Result.failure(Exception("S3 桶名或 AccessKey/SecretKey 不能为空"))
                }
                val provider = S3StorageProvider(
                    endpoint = creds.s3Endpoint,
                    region = creds.s3Region,
                    bucket = creds.s3Bucket,
                    accessKey = creds.s3AccessKey,
                    secretKey = creds.s3SecretKey,
                    pathPrefix = creds.s3PathPrefix
                )

                // 1. Register self in global/device_registry.json
                val regPath = "global/device_registry.json"
                val regRead = provider.readObject(regPath)
                val regObj = if (regRead.isSuccess) {
                    try { JSONObject(String(regRead.getOrThrow(), Charsets.UTF_8)) } catch (_: Exception) { JSONObject() }
                } else JSONObject()

                val devicesMap = regObj.optJSONObject("devices") ?: JSONObject()
                devicesMap.put(deviceId, "Android Device (${android.os.Build.MODEL ?: "Phone"})")
                regObj.put("devices", devicesMap)
                val regBytes = regObj.toString(2).toByteArray(Charsets.UTF_8)
                val regWriteRes = provider.writeObject(regPath, regBytes)
                if (regWriteRes.isFailure) {
                    return@withContext Result.failure(regWriteRes.exceptionOrNull() ?: Exception("设备注册表写入失败"))
                }

                // 2. Upload snapshot to devices/{deviceId}/snapshots/snapshot.json
                val snapObj = buildDeviceSnapshot(
                    deviceId, nextSeq, localCourses, localSchedules, localExceptions, localSemesters,
                    localFocusRecords, localStudyTasks, localTombstones, localTimetableProfiles
                )
                val snapBytes = snapObj.toString(2).toByteArray(Charsets.UTF_8)
                val snapPath = "devices/$deviceId/snapshots/snapshot.json"
                val writeSnapRes = provider.writeObject(snapPath, snapBytes)
                if (writeSnapRes.isFailure) {
                    return@withContext Result.failure(writeSnapRes.exceptionOrNull() ?: Exception("快照写入失败"))
                }

                // 3. Upload append-only revision log to devices/{deviceId}/revisions/
                val revObj = buildDeviceRevision(deviceId, nextSeq, isoDateFormatter)
                val revBytes = revObj.toString(2).toByteArray(Charsets.UTF_8)
                val revWriteRes = provider.writeObject("devices/$deviceId/revisions/$revFileName", revBytes)
                if (revWriteRes.isFailure) {
                    return@withContext Result.failure(revWriteRes.exceptionOrNull() ?: Exception("修订日志写入失败"))
                }

                // 4. Upload manifest to devices/{deviceId}/device_manifest.json
                val manifestObj = buildDeviceManifest(deviceId, nextSeq, "revisions/$revFileName", isoDateFormatter)
                val manifestBytes = manifestObj.toString(2).toByteArray(Charsets.UTF_8)
                val manifestWriteRes = provider.writeObject("devices/$deviceId/device_manifest.json", manifestBytes)
                if (manifestWriteRes.isFailure) {
                    return@withContext Result.failure(manifestWriteRes.exceptionOrNull() ?: Exception("设备清单写入失败"))
                }

                // 5. Ingest peer snapshots only when their manifest sequence advanced
                reloadLocalStateForPeerMerge()
                val peerKeys = devicesMap.keys()
                while (peerKeys.hasNext()) {
                    val peerId = peerKeys.next()
                    if (peerId == deviceId || !isValidPeerId(peerId)) continue
                    peersFound++

                    val manifestRead = provider.readObject("devices/$peerId/device_manifest.json")
                    val peerManifest = if (manifestRead.isSuccess) {
                        runCatching { JSONObject(String(manifestRead.getOrThrow(), Charsets.UTF_8)) }.getOrNull()
                    } else null
                    val peerKey = peerId.lowercase()
                    val hasNeverSynced = peerKey !in peerCursors
                    val previousSeen = peerCursors[peerKey] ?: 0
                    val manifestSeq = peerManifest?.optInt("latestSequence", -1)?.takeIf { it >= 0 }
                    val peerSeq = manifestSeq ?: if (hasNeverSynced) 1 else 0
                    if (peerSeq <= previousSeen && !hasNeverSynced) continue

                    val snapRel = safeSnapshotRelPath(peerManifest?.optString("snapshotFile"))
                    val peerSnapRead = provider.readObject("devices/$peerId/$snapRel")
                    if (peerSnapRead.isSuccess) {
                        try {
                            val peerSnapJson = JSONObject(String(peerSnapRead.getOrThrow(), Charsets.UTF_8))
                            downloadedCount += mergePeerSnapshot(
                                peerSnapJson = peerSnapJson,
                                localCourses = localCourses,
                                localSchedules = localSchedules,
                                localExceptions = localExceptions,
                                localSemesters = localSemesters,
                                localFocusRecords = localFocusRecords,
                                localStudyTasks = localStudyTasks,
                                localTombstones = localTombstones,
                                localTimetableProfiles = localTimetableProfiles
                            )
                            val appliedSeq = peerSnapJson.optInt("sequence", previousSeen)
                            val targetSeq = manifestSeq ?: maxOf(appliedSeq, 1)
                            val newCursor = if (appliedSeq >= targetSeq) maxOf(previousSeen, targetSeq) else maxOf(previousSeen, appliedSeq)
                            if (manifestSeq != null || appliedSeq > 0) {
                                peerCursors[peerKey] = newCursor
                                cursorUpdates[peerKey] = newCursor
                            }
                        } catch (_: Exception) {}
                    }
                }

                if (currentDataSignature() != loadedSignature) {
                    org.classflow.data.local.SettingsManager.setSyncSequence(context, nextSeq)
                    lastSyncStatus = "同步期间本地数据已变化，已保留本地编辑"
                    return@withContext Result.failure(Exception("同步期间本地数据已变化，已保留本地编辑；请重新同步"))
                }
                // Re-publish when new/updated peer fields were merged, or local data changed while
                // the initial snapshot was uploading, so cloud state stays consistent.
                if (downloadedCount > 0 || peerMergeChanged() || loadedSignature != initialSignature) {
                    val mergedSeq = nextSeq + 1
                    val updatedSnap = buildDeviceSnapshot(
                        deviceId, mergedSeq, localCourses, localSchedules, localExceptions, localSemesters,
                        localFocusRecords, localStudyTasks, localTombstones, localTimetableProfiles
                    )
                    val republishSnap = provider.writeObject(snapPath, updatedSnap.toString(2).toByteArray(Charsets.UTF_8))
                    val mergedRevFile = String.format("%06d_%s.json", mergedSeq, UUID.randomUUID().toString())
                    val mergedRev = buildDeviceRevision(deviceId, mergedSeq, isoDateFormatter)
                    val republishRev = provider.writeObject(
                        "devices/$deviceId/revisions/$mergedRevFile", mergedRev.toString(2).toByteArray(Charsets.UTF_8)
                    )
                    val mergedManifest = buildDeviceManifest(deviceId, mergedSeq, "revisions/$mergedRevFile", isoDateFormatter)
                    val republishManifest = provider.writeObject(
                        "devices/$deviceId/device_manifest.json", mergedManifest.toString(2).toByteArray(Charsets.UTF_8)
                    )
                    val republishFailures = listOf(republishSnap, republishRev, republishManifest).filter { it.isFailure }
                    if (republishFailures.isNotEmpty()) {
                        org.classflow.data.local.SettingsManager.setSyncSequence(context, nextSeq)
                        lastSyncStatus = "合并结果发布失败"
                        return@withContext Result.failure(
                            Exception("合并结果发布失败: ${republishFailures.first().exceptionOrNull()?.message}")
                        )
                    }
                    finalSeq = mergedSeq
                }
            } else if (creds.providerType == "webdav") {
                if (creds.webdavUrl.isBlank() || creds.webdavUsername.isBlank() || creds.webdavPassword.isBlank()) {
                    return@withContext Result.failure(Exception("WebDAV 地址、账号或密码不能为空"))
                }
                val provider = WebDAVStorageProvider(
                    serverUrl = creds.webdavUrl,
                    username = creds.webdavUsername,
                    appPassword = creds.webdavPassword,
                    rootDirectory = creds.webdavRootDir
                )

                // 1. Register self
                val regPath = "global/device_registry.json"
                val regRead = provider.downloadFile(regPath)
                val regObj = if (regRead.isSuccess) {
                    try { JSONObject(String(regRead.getOrThrow(), Charsets.UTF_8)) } catch (_: Exception) { JSONObject() }
                } else JSONObject()

                val devicesMap = regObj.optJSONObject("devices") ?: JSONObject()
                devicesMap.put(deviceId, "Android Device (${android.os.Build.MODEL ?: "Phone"})")
                regObj.put("devices", devicesMap)
                val regBytes = regObj.toString(2).toByteArray(Charsets.UTF_8)
                val regWriteRes = provider.uploadFile(regPath, regBytes)
                if (regWriteRes.isFailure) {
                    return@withContext Result.failure(regWriteRes.exceptionOrNull() ?: Exception("设备注册表写入失败"))
                }

                // 2. Snapshot
                val snapObj = buildDeviceSnapshot(
                    deviceId, nextSeq, localCourses, localSchedules, localExceptions, localSemesters,
                    localFocusRecords, localStudyTasks, localTombstones, localTimetableProfiles
                )
                val snapBytes = snapObj.toString(2).toByteArray(Charsets.UTF_8)
                val snapPath = "devices/$deviceId/snapshots/snapshot.json"
                val writeSnapRes = provider.uploadFile(snapPath, snapBytes)
                if (writeSnapRes.isFailure) {
                    return@withContext Result.failure(writeSnapRes.exceptionOrNull() ?: Exception("快照写入失败"))
                }

                // 3. Upload revision log
                val revObj = buildDeviceRevision(deviceId, nextSeq, isoDateFormatter)
                val revBytes = revObj.toString(2).toByteArray(Charsets.UTF_8)
                val revWriteRes = provider.uploadFile("devices/$deviceId/revisions/$revFileName", revBytes)
                if (revWriteRes.isFailure) {
                    return@withContext Result.failure(revWriteRes.exceptionOrNull() ?: Exception("修订日志写入失败"))
                }

                // 4. Manifest
                val manifestObj = buildDeviceManifest(deviceId, nextSeq, "revisions/$revFileName", isoDateFormatter)
                val manifestBytes = manifestObj.toString(2).toByteArray(Charsets.UTF_8)
                val manifestWriteRes = provider.uploadFile("devices/$deviceId/device_manifest.json", manifestBytes)
                if (manifestWriteRes.isFailure) {
                    return@withContext Result.failure(manifestWriteRes.exceptionOrNull() ?: Exception("设备清单写入失败"))
                }

                // 5. Ingest peers only when their manifest sequence advanced
                reloadLocalStateForPeerMerge()
                val peerKeys = devicesMap.keys()
                while (peerKeys.hasNext()) {
                    val peerId = peerKeys.next()
                    if (peerId == deviceId || !isValidPeerId(peerId)) continue
                    peersFound++

                    val manifestRead = provider.downloadFile("devices/$peerId/device_manifest.json")
                    val peerManifest = if (manifestRead.isSuccess) {
                        runCatching { JSONObject(String(manifestRead.getOrThrow(), Charsets.UTF_8)) }.getOrNull()
                    } else null
                    val peerKey = peerId.lowercase()
                    val hasNeverSynced = peerKey !in peerCursors
                    val previousSeen = peerCursors[peerKey] ?: 0
                    val manifestSeq = peerManifest?.optInt("latestSequence", -1)?.takeIf { it >= 0 }
                    val peerSeq = manifestSeq ?: if (hasNeverSynced) 1 else 0
                    if (peerSeq <= previousSeen && !hasNeverSynced) continue

                    val snapRel = safeSnapshotRelPath(peerManifest?.optString("snapshotFile"))
                    val peerSnapRead = provider.downloadFile("devices/$peerId/$snapRel")
                    if (peerSnapRead.isSuccess) {
                        try {
                            val peerSnapJson = JSONObject(String(peerSnapRead.getOrThrow(), Charsets.UTF_8))
                            downloadedCount += mergePeerSnapshot(
                                peerSnapJson = peerSnapJson,
                                localCourses = localCourses,
                                localSchedules = localSchedules,
                                localExceptions = localExceptions,
                                localSemesters = localSemesters,
                                localFocusRecords = localFocusRecords,
                                localStudyTasks = localStudyTasks,
                                localTombstones = localTombstones,
                                localTimetableProfiles = localTimetableProfiles
                            )
                            val appliedSeq = peerSnapJson.optInt("sequence", previousSeen)
                            val targetSeq = manifestSeq ?: maxOf(appliedSeq, 1)
                            val newCursor = if (appliedSeq >= targetSeq) maxOf(previousSeen, targetSeq) else maxOf(previousSeen, appliedSeq)
                            if (manifestSeq != null || appliedSeq > 0) {
                                peerCursors[peerKey] = newCursor
                                cursorUpdates[peerKey] = newCursor
                            }
                        } catch (_: Exception) {}
                    }
                }

                if (currentDataSignature() != loadedSignature) {
                    org.classflow.data.local.SettingsManager.setSyncSequence(context, nextSeq)
                    lastSyncStatus = "同步期间本地数据已变化，已保留本地编辑"
                    return@withContext Result.failure(Exception("同步期间本地数据已变化，已保留本地编辑；请重新同步"))
                }
                // Re-publish when new/updated peer fields were merged, or local data changed while
                // the initial snapshot was uploading, so cloud state stays consistent.
                if (downloadedCount > 0 || peerMergeChanged() || loadedSignature != initialSignature) {
                    val mergedSeq = nextSeq + 1
                    val updatedSnap = buildDeviceSnapshot(
                        deviceId, mergedSeq, localCourses, localSchedules, localExceptions, localSemesters,
                        localFocusRecords, localStudyTasks, localTombstones, localTimetableProfiles
                    )
                    val republishSnap = provider.uploadFile(snapPath, updatedSnap.toString(2).toByteArray(Charsets.UTF_8))
                    val mergedRevFile = String.format("%06d_%s.json", mergedSeq, UUID.randomUUID().toString())
                    val mergedRev = buildDeviceRevision(deviceId, mergedSeq, isoDateFormatter)
                    val republishRev = provider.uploadFile(
                        "devices/$deviceId/revisions/$mergedRevFile", mergedRev.toString(2).toByteArray(Charsets.UTF_8)
                    )
                    val mergedManifest = buildDeviceManifest(deviceId, mergedSeq, "revisions/$mergedRevFile", isoDateFormatter)
                    val republishManifest = provider.uploadFile(
                        "devices/$deviceId/device_manifest.json", mergedManifest.toString(2).toByteArray(Charsets.UTF_8)
                    )
                    val republishFailures = listOf(republishSnap, republishRev, republishManifest).filter { it.isFailure }
                    if (republishFailures.isNotEmpty()) {
                        org.classflow.data.local.SettingsManager.setSyncSequence(context, nextSeq)
                        lastSyncStatus = "合并结果发布失败"
                        return@withContext Result.failure(
                            Exception("合并结果发布失败: ${republishFailures.first().exceptionOrNull()?.message}")
                        )
                    }
                    finalSeq = mergedSeq
                }
            }

            if (creds.providerType != "s3" && creds.providerType != "webdav") {
                return@withContext Result.failure(Exception("不支持的云服务类型"))
            }
            if (currentDataSignature() != loadedSignature) {
                org.classflow.data.local.SettingsManager.setSyncSequence(context, finalSeq)
                lastSyncStatus = "同步期间本地数据已变化，已保留本地编辑"
                return@withContext Result.failure(Exception("同步期间本地数据已变化，已保留本地编辑；请重新同步"))
            }
            // Atomically save local merged state under lock after re-verifying data signature
            val activeSem = localSemesters.find { it.isCurrent } ?: localSemesters.firstOrNull()
            val committed = org.classflow.data.local.CourseDataManager.commitSyncState(
                context = context,
                courses = localCourses,
                schedules = localSchedules,
                exceptions = localExceptions,
                semesters = localSemesters,
                sectionTimes = activeSem?.sections?.takeIf { it.isNotEmpty() },
                focusRecords = localFocusRecords,
                studyTasks = localStudyTasks,
                tombstones = localTombstones,
                timetableProfiles = localTimetableProfiles,
                preserveLocalScheduleExclusions = true,
                expectedSignature = { currentDataSignature() == loadedSignature }
            )
            if (!committed) {
                org.classflow.data.local.SettingsManager.setSyncSequence(context, finalSeq)
                lastSyncStatus = "同步期间本地数据已变化，已保留本地编辑"
                return@withContext Result.failure(Exception("同步期间本地数据已变化，已保留本地编辑；请重新同步"))
            }
            org.classflow.data.local.SettingsManager.setSyncSequence(context, finalSeq)
            cursorUpdates.forEach { (peerId, sequence) ->
                org.classflow.data.local.SettingsManager.setPeerSyncSequence(context, peerId, sequence)
            }

            lastSyncTimestamp = System.currentTimeMillis()
            val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(lastSyncTimestamp))
            lastSyncStatus = "已同步 ($timeStr)"

            val summary = SyncResultSummary(
                uploadedCount = 1,
                downloadedCount = downloadedCount,
                mergedCoursesCount = localCourses.size,
                peerDevicesCount = peersFound,
                activeCoursesCount = localCourses.size
            )
            Result.success(summary)
        } catch (e: Exception) {
            lastSyncStatus = "同步失败: ${e.message}"
            Result.failure(e)
        }
    }

    /**
     * Forces full download of cloud/peer snapshot, clearing all local tombstones and overwriting local state.
     * Guarantees recovery from local deletions or tombstone conflicts.
     */
    suspend fun executeForcePullFromCloud(context: Context): Result<SyncResultSummary> = syncMutex.withLock {
        org.classflow.automation.AutomationGate.beginSync()
        try { executeForcePullFromCloudInternal(context) } finally { org.classflow.automation.AutomationGate.endSync() }
    }

    internal data class PeerSnapshotCandidate(
        val peerId: String,
        val snapshot: JSONObject,
        val lastUpdatedMillis: Long,
        val sequence: Int
    )

    internal fun parseManifestUpdatedMillis(lastUpdated: String?): Long {
        if (lastUpdated.isNullOrBlank()) return Long.MIN_VALUE
        return runCatching { java.time.Instant.parse(lastUpdated).toEpochMilli() }.getOrElse { Long.MIN_VALUE }
    }

    internal fun selectBestPeerSnapshot(candidates: List<PeerSnapshotCandidate>): JSONObject? {
        if (candidates.isEmpty()) return null
        return candidates.maxWithOrNull(
            compareBy<PeerSnapshotCandidate>(
                { (it.snapshot.optJSONArray("courses")?.length() ?: 0) > 0 },
                { it.lastUpdatedMillis },
                { maxOf(it.sequence, it.snapshot.optInt("sequence", 0)) },
                { it.snapshot.optJSONArray("courses")?.length() ?: 0 }
            )
        )?.snapshot
    }

    private fun buildSnapshotObject(
        deviceId: String,
        sequence: Int,
        courses: List<Course>,
        schedules: List<CalendarEvent>,
        exceptions: List<ScheduleException>,
        semesters: List<Semester>,
        focusRecords: List<FocusRecord>,
        studyTasks: List<StudyTask>,
        tombstones: List<SyncTombstone>,
        timetableProfiles: List<TimetableProfile>
    ): JSONObject {
        val snapObj = JSONObject()
        snapObj.put("deviceId", deviceId)
        snapObj.put("sequence", sequence)
        snapObj.put("courses", JSONArray(org.classflow.data.local.CourseDataManager.serializeCourses(courses)))
        val schedsJson = JSONArray(org.classflow.data.local.CourseDataManager.serializeSchedules(schedules))
        snapObj.put("schedules", schedsJson)
        snapObj.put("calendarEvents", schedsJson)
        snapObj.put("exceptions", JSONArray(org.classflow.data.local.CourseDataManager.serializeExceptions(exceptions)))
        snapObj.put("semesters", JSONArray(org.classflow.data.local.CourseDataManager.serializeSemesters(semesters)))
        val focusRecordsJson = JSONArray(org.classflow.data.local.CourseDataManager.serializeFocusRecords(focusRecords))
        snapObj.put("focusRecords", focusRecordsJson)
        snapObj.put("pomodoroRecords", focusRecordsJson)
        val studyTasksJson = JSONArray(org.classflow.data.local.CourseDataManager.serializeStudyTasks(studyTasks))
        snapObj.put("studyTasks", studyTasksJson)
        snapObj.put("pomodoroTasks", studyTasksJson)
        val gcedTombstones = org.classflow.data.local.CourseDataManager.garbageCollectTombstones(tombstones)
        snapObj.put("tombstones", JSONArray(org.classflow.data.local.CourseDataManager.serializeTombstones(gcedTombstones)))
        snapObj.put("timetableProfiles", JSONArray(org.classflow.data.local.CourseDataManager.serializeTimetableProfiles(timetableProfiles)))
        return snapObj
    }

    private suspend fun executeForcePullFromCloudInternal(context: Context): Result<SyncResultSummary> = withContext(Dispatchers.IO) {
        try {
            val creds = org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
            if (creds.providerType == "none") {
                return@withContext Result.failure(Exception("请先在设置中配置云存储服务 (S3 / WebDAV)"))
            }
            val deviceId = org.classflow.data.local.SettingsManager.getOrCreateSyncDeviceId(context)
            val nextSeq = org.classflow.data.local.SettingsManager.getSyncSequence(context) + 1
            val isoDateFormatter = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }

            suspend fun readObjectForProvider(path: String): Result<ByteArray> = when (creds.providerType) {
                "s3" -> S3StorageProvider(
                    endpoint = creds.s3Endpoint,
                    region = creds.s3Region,
                    bucket = creds.s3Bucket,
                    accessKey = creds.s3AccessKey,
                    secretKey = creds.s3SecretKey,
                    pathPrefix = creds.s3PathPrefix
                ).readObject(path)
                else -> WebDAVStorageProvider(
                    serverUrl = creds.webdavUrl,
                    username = creds.webdavUsername,
                    appPassword = creds.webdavPassword,
                    rootDirectory = creds.webdavRootDir
                ).downloadFile(path)
            }

            suspend fun writeObjectForProvider(path: String, bytes: ByteArray): Result<Unit> = when (creds.providerType) {
                "s3" -> S3StorageProvider(
                    endpoint = creds.s3Endpoint,
                    region = creds.s3Region,
                    bucket = creds.s3Bucket,
                    accessKey = creds.s3AccessKey,
                    secretKey = creds.s3SecretKey,
                    pathPrefix = creds.s3PathPrefix
                ).writeObject(path, bytes).map { }
                else -> WebDAVStorageProvider(
                    serverUrl = creds.webdavUrl,
                    username = creds.webdavUsername,
                    appPassword = creds.webdavPassword,
                    rootDirectory = creds.webdavRootDir
                ).uploadFile(path, bytes).map { }
            }

            // 1. Validate credentials/registry/snapshot before touching local tombstones
            val regRead = readObjectForProvider("global/device_registry.json")
            if (regRead.isFailure) {
                return@withContext Result.failure(Exception("无法读取云端设备注册表，云端可能为空"))
            }
            val regObj = JSONObject(String(regRead.getOrThrow(), Charsets.UTF_8))
            val devicesMap = regObj.optJSONObject("devices") ?: JSONObject()

            val candidates = mutableListOf<PeerSnapshotCandidate>()
            val keys = devicesMap.keys()
            while (keys.hasNext()) {
                val peerId = keys.next()
                if (peerId == deviceId || !isValidPeerId(peerId)) continue
                val manifestObj = readObjectForProvider("devices/$peerId/device_manifest.json").getOrNull()?.let {
                    runCatching { JSONObject(String(it, Charsets.UTF_8)) }.getOrNull()
                }
                val snapRelPath = safeSnapshotRelPath(manifestObj?.optString("snapshotFile"))
                val peerSnapRead = readObjectForProvider("devices/$peerId/$snapRelPath")
                if (peerSnapRead.isSuccess) {
                    runCatching {
                        val snap = JSONObject(String(peerSnapRead.getOrThrow(), Charsets.UTF_8))
                        candidates.add(
                            PeerSnapshotCandidate(
                                peerId = peerId,
                                snapshot = snap,
                                lastUpdatedMillis = parseManifestUpdatedMillis(manifestObj?.optString("lastUpdated")),
                                sequence = manifestObj?.optInt("latestSequence", 0) ?: 0
                            )
                        )
                    }
                }
            }

            val targetSnap = selectBestPeerSnapshot(candidates)
                ?: return@withContext Result.failure(Exception("未在云端找到其他设备的有效快照"))

            val targetTombstonesArr = targetSnap.optJSONArray("tombstones")
            val targetTombstones = if (targetTombstonesArr != null) {
                org.classflow.data.local.CourseDataManager.garbageCollectTombstones(
                    org.classflow.data.local.CourseDataManager.deserializeTombstones(targetTombstonesArr.toString())
                )
            } else emptyList()
            val tombstoneIdsLower = targetTombstones.mapNotNull { t ->
                runCatching { UUID.fromString(t.entityId).toString().lowercase() }.getOrNull() ?: t.entityId.lowercase()
            }.toSet()

            val peerCoursesArr = targetSnap.optJSONArray("courses")
            val courses = (if (peerCoursesArr != null) org.classflow.data.local.CourseDataManager.deserializeCourses(peerCoursesArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower }
                .map { c -> c.copy(schedules = c.schedules.filterNot { it.id.lowercase() in tombstoneIdsLower }) }
            val peerSchedsArr = targetSnap.optJSONArray("calendarEvents") ?: targetSnap.optJSONArray("schedules")
            val localExclusionsBySchedule = org.classflow.data.local.CourseDataManager.loadSchedules(context)
                .associateBy { it.id.lowercase() }
            val scheds = (if (peerSchedsArr != null) org.classflow.data.local.CourseDataManager.deserializeSchedules(peerSchedsArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower }
                .map { incoming ->
                    val local = localExclusionsBySchedule[incoming.id.lowercase()]
                    if (local != null && local.excludedDates.isNotEmpty()) {
                        incoming.copy(excludedDates = (incoming.excludedDates + local.excludedDates).distinct().sorted())
                    } else incoming
                }
            val peerExcArr = targetSnap.optJSONArray("exceptions")
            val exceptions = (if (peerExcArr != null) org.classflow.data.local.CourseDataManager.deserializeExceptions(peerExcArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower || it.scheduleId.lowercase() in tombstoneIdsLower }
            val peerSemArr = targetSnap.optJSONArray("semesters")
            val semesters = (if (peerSemArr != null) org.classflow.data.local.CourseDataManager.deserializeSemesters(peerSemArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower }
            val peerFocusArr = targetSnap.optJSONArray("pomodoroRecords") ?: targetSnap.optJSONArray("focusRecords")
            val focusRecords = (if (peerFocusArr != null) org.classflow.data.local.CourseDataManager.deserializeFocusRecords(peerFocusArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower }
            val peerTaskArr = targetSnap.optJSONArray("pomodoroTasks") ?: targetSnap.optJSONArray("studyTasks")
            val studyTasks = (if (peerTaskArr != null) org.classflow.data.local.CourseDataManager.deserializeStudyTasks(peerTaskArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower }
            val peerProfileArr = targetSnap.optJSONArray("timetableProfiles")
            val pulledTimetableProfiles = if (peerProfileArr != null) {
                runCatching {
                    org.classflow.data.local.CourseDataManager.deserializeTimetableProfiles(peerProfileArr.toString())
                }.getOrElse { emptyList() }.filterNot { it.id.lowercase() in tombstoneIdsLower }
            } else emptyList()

            // A peer snapshot without semesters must not erase local semesters or publish an empty
            // semester list while courses still reference them (macOS keeps local in this case).
            val resolvedSemesters = if (semesters.isNotEmpty()) semesters else {
                org.classflow.data.local.CourseDataManager.loadSemesters(context)
            }
            val resolvedSectionTimes = if (semesters.isNotEmpty()) {
                val activeSem = resolvedSemesters.find { it.isCurrent } ?: resolvedSemesters.firstOrNull()
                activeSem?.sections?.takeIf { it.isNotEmpty() }
            } else null
            val resolvedTimetableProfiles = if (pulledTimetableProfiles.isNotEmpty()) pulledTimetableProfiles else {
                org.classflow.data.local.CourseDataManager.loadTimetableProfiles(context)
            }
            val committed = org.classflow.data.local.CourseDataManager.commitSyncState(
                context = context,
                courses = courses,
                schedules = scheds,
                exceptions = exceptions,
                semesters = if (semesters.isNotEmpty()) semesters else null,
                sectionTimes = resolvedSectionTimes,
                focusRecords = focusRecords,
                studyTasks = studyTasks,
                tombstones = targetTombstones,
                timetableProfiles = if (pulledTimetableProfiles.isNotEmpty()) pulledTimetableProfiles else null,
                preserveLocalScheduleExclusions = false
            )
            if (!committed) {
                lastSyncStatus = "本地写入失败，已取消恢复"
                return@withContext Result.failure(Exception("本地写入失败，已取消恢复"))
            }

            // Publish Android's newly overwritten state directly without merging stale peer snapshots back in.
            devicesMap.put(deviceId, "Android Device (${android.os.Build.MODEL ?: "Phone"})")
            regObj.put("devices", devicesMap)
            val regWrite = writeObjectForProvider("global/device_registry.json", regObj.toString(2).toByteArray(Charsets.UTF_8))

            val snapObj = buildSnapshotObject(
                deviceId = deviceId,
                sequence = nextSeq,
                courses = courses,
                schedules = scheds,
                exceptions = exceptions,
                semesters = resolvedSemesters,
                focusRecords = focusRecords,
                studyTasks = studyTasks,
                tombstones = targetTombstones,
                timetableProfiles = resolvedTimetableProfiles
            )
            val snapWrite = writeObjectForProvider("devices/$deviceId/snapshots/snapshot.json", snapObj.toString(2).toByteArray(Charsets.UTF_8))

            val revFileName = String.format("%06d_%s.json", nextSeq, UUID.randomUUID().toString())
            val revObj = JSONObject().apply {
                put("opId", UUID.randomUUID().toString())
                put("deviceId", deviceId)
                put("sequence", nextSeq)
                put("timestamp", isoDateFormatter.format(Date()))
                put("entityType", "snapshot")
                put("entityId", UUID.randomUUID().toString())
                put("action", "FORCE_PULL")
            }
            val revWrite = writeObjectForProvider("devices/$deviceId/revisions/$revFileName", revObj.toString(2).toByteArray(Charsets.UTF_8))

            val manifestObj = JSONObject().apply {
                put("schemaVersion", 1)
                put("deviceId", deviceId)
                put("deviceName", "Android Device (${android.os.Build.MODEL ?: "Phone"})")
                put("clientVersion", "2.0.1")
                put("lastUpdated", isoDateFormatter.format(Date()))
                put("latestSequence", nextSeq)
                put("latestRevisionFile", "revisions/$revFileName")
                put("snapshotFile", "snapshots/snapshot.json")
            }
            val manifestWrite = writeObjectForProvider("devices/$deviceId/device_manifest.json", manifestObj.toString(2).toByteArray(Charsets.UTF_8))
            val failedWrites = listOf(regWrite, snapWrite, revWrite, manifestWrite).filter { it.isFailure }
            if (failedWrites.isNotEmpty()) {
                lastSyncStatus = "本地已恢复，但云端状态发布失败"
                return@withContext Result.failure(Exception("本地已恢复，但云端状态发布失败: ${failedWrites.first().exceptionOrNull()?.message}"))
            }
            org.classflow.data.local.SettingsManager.setSyncSequence(context, nextSeq)

            lastSyncTimestamp = System.currentTimeMillis()
            val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(lastSyncTimestamp))
            lastSyncStatus = "已全量恢复 (${courses.size}门课程, $timeStr)"

            Result.success(SyncResultSummary(uploadedCount = 1, downloadedCount = courses.size, mergedCoursesCount = courses.size, peerDevicesCount = candidates.size, activeCoursesCount = courses.size))
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /**
     * Tests connectivity with the configured storage provider.
     */
    suspend fun testConnection(context: Context): Result<Boolean> = withContext(Dispatchers.IO) {
        val creds = org.classflow.data.local.SettingsManager.loadSyncCredentials(context)
        when (creds.providerType) {
            "s3" -> {
                val provider = S3StorageProvider(
                    endpoint = creds.s3Endpoint,
                    region = creds.s3Region,
                    bucket = creds.s3Bucket,
                    accessKey = creds.s3AccessKey,
                    secretKey = creds.s3SecretKey,
                    pathPrefix = creds.s3PathPrefix
                )
                provider.testConnection()
            }
            "webdav" -> {
                val provider = WebDAVStorageProvider(
                    serverUrl = creds.webdavUrl,
                    username = creds.webdavUsername,
                    appPassword = creds.webdavPassword,
                    rootDirectory = creds.webdavRootDir
                )
                provider.testConnection()
            }
            else -> Result.failure(Exception("未选择存储服务提供商"))
        }
    }
}

data class SyncResultSummary(
    val uploadedCount: Int = 0,
    val downloadedCount: Int = 0,
    val mergedCoursesCount: Int = 0,
    val peerDevicesCount: Int = 0,
    val activeCoursesCount: Int = 0
)
