package org.classflow.sync

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.classflow.data.model.*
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
                sObj.put("dayOfWeek", s.dayOfWeek)
                sObj.put("startSection", s.startSection)
                sObj.put("endSection", s.endSection)
                sObj.put("classroom", s.classroom ?: "")
                sObj.put("teacher", s.teacher ?: "")
                sObj.put("weekPattern", s.weekPattern.name)
                val weeksArr = JSONArray()
                s.customWeeks.forEach { weeksArr.put(it) }
                sObj.put("customWeeks", weeksArr)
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
                val schedList = mutableListOf<CourseSchedule>()
                val schedArr = cObj.optJSONArray("schedules")
                if (schedArr != null) {
                    for (j in 0 until schedArr.length()) {
                        val sObj = schedArr.getJSONObject(j)
                        val customWeeks = mutableListOf<Int>()
                        val weeksArr = sObj.optJSONArray("customWeeks")
                        if (weeksArr != null) {
                            for (w in 0 until weeksArr.length()) {
                                customWeeks.add(weeksArr.getInt(w))
                            }
                        }
                        val wpName = sObj.optString("weekPattern", "ALL")
                        val wp = try { WeekPatternType.valueOf(wpName) } catch (e: Exception) { WeekPatternType.ALL }
                        schedList.add(
                            CourseSchedule(
                                id = sObj.optString("id", UUID.randomUUID().toString()),
                                dayOfWeek = sObj.optInt("dayOfWeek", 1),
                                startSection = sObj.optInt("startSection", 1),
                                endSection = sObj.optInt("endSection", 2),
                                classroom = sObj.optString("classroom").ifEmpty { null },
                                teacher = sObj.optString("teacher").ifEmpty { null },
                                weekPattern = wp,
                                customWeeks = customWeeks
                            )
                        )
                    }
                }
                courses.add(
                    Course(
                        id = cObj.optString("id", UUID.randomUUID().toString()),
                        semesterId = cObj.optString("semesterId", "sem_1"),
                        name = cObj.optString("name", "未命名课程"),
                        teacher = cObj.optString("teacher").ifEmpty { null },
                        credit = if (cObj.has("credit") && !cObj.isNull("credit")) {
                            val num = cObj.optDouble("credit")
                            if (num.isNaN()) null else num
                        } else null,
                        color = cObj.optString("color", "#4F46E5"),
                        notes = cObj.optString("notes").ifEmpty { null },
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
                val existing = localTombstones.find { it.entityId == pt.entityId }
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
            if (uuid == null) listOf(tombstone.entityId, tombstone.entityId.lowercase()) else listOf(uuid.lowercase(), uuid.uppercase())
        }.toSet()

        // 2. Purge local entities that match tombstones
        localCourses.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds }
        for (i in localCourses.indices) {
            val c = localCourses[i]
            val filteredScheds = c.schedules.filter { it.id !in tombstoneIds && it.id.lowercase() !in tombstoneIds }
            if (filteredScheds.size != c.schedules.size) {
                localCourses[i] = c.copy(schedules = filteredScheds)
            }
        }
        localSchedules.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds }
        localExceptions.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds || it.scheduleId in tombstoneIds || it.scheduleId.lowercase() in tombstoneIds }
        localSemesters.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds }
        localFocusRecords.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds }
        localStudyTasks.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds }
        localTimetableProfiles.removeAll { it.id in tombstoneIds || it.id.lowercase() in tombstoneIds }

        // 3. Merge Semesters first to establish peer-to-local semesterId mapping (by id or by name)
        val semesterIdMapping = mutableMapOf<String, String>()
        val peerSemestersArr = peerSnapJson.optJSONArray("semesters")
        if (peerSemestersArr != null) {
            val peerSems = org.classflow.data.local.CourseDataManager.deserializeSemesters(peerSemestersArr.toString())
            for (pSem in peerSems) {
                if (pSem.id in tombstoneIds) continue
                val trimmedName = pSem.name.trim()
                val existingById = localSemesters.indexOfFirst { it.id == pSem.id }
                val existingByName = localSemesters.indexOfFirst { it.name.trim() == trimmedName }

                val defaultTimes = org.classflow.data.local.CourseDataManager.defaultSectionTimes()
                if (existingById >= 0) {
                    semesterIdMapping[pSem.id] = pSem.id
                    val cur = localSemesters[existingById]
                    val isCurDefault = cur.sections.isEmpty() || cur.sections == defaultTimes
                    val resolvedSections = if (pSem.sections.isNotEmpty() && (isCurDefault || pSem.sections != cur.sections)) pSem.sections else cur.sections
                    localSemesters[existingById] = cur.copy(
                        totalWeeks = maxOf(cur.totalWeeks, pSem.totalWeeks),
                        sections = resolvedSections
                    )
                } else if (existingByName >= 0) {
                    val cur = localSemesters[existingByName]
                    semesterIdMapping[pSem.id] = cur.id
                    val isCurDefault = cur.sections.isEmpty() || cur.sections == defaultTimes
                    val resolvedSections = if (pSem.sections.isNotEmpty() && (isCurDefault || pSem.sections != cur.sections)) pSem.sections else cur.sections
                    localSemesters[existingByName] = cur.copy(
                        totalWeeks = maxOf(cur.totalWeeks, pSem.totalWeeks),
                        sections = resolvedSections
                    )
                } else {
                    val finalSections = if (pSem.sections.isNotEmpty()) pSem.sections else defaultTimes
                    localSemesters.add(pSem.copy(sections = finalSections))
                    semesterIdMapping[pSem.id] = pSem.id
                }
            }
        }
        val defaultSemId = localSemesters.firstOrNull()?.id ?: ""

        // 4. Merge Courses
        for (pc in peerCourses) {
            if (pc.id in tombstoneIds) continue
            val targetSemId = pc.semesterId?.let {
                semesterIdMapping[it] ?: if (localSemesters.any { s -> s.id == it }) it else defaultSemId
            } ?: defaultSemId
            val pcName = pc.name.trim()

            val existingById = localCourses.indexOfFirst { it.id == pc.id }
            val existingByName = localCourses.indexOfFirst {
                (it.semesterId == targetSemId || (it.semesterId.isNullOrBlank() && targetSemId == defaultSemId)) && it.name.trim().equals(pcName, ignoreCase = true)
            }

            if (existingById >= 0) {
                val existing = localCourses[existingById]
                val mergedScheds = mergeCourseSchedules(existing.schedules, pc.schedules, tombstoneIds)
                localCourses[existingById] = existing.copy(
                    semesterId = targetSemId,
                    credit = pc.credit ?: existing.credit,
                    schedules = mergedScheds
                )
            } else if (existingByName >= 0) {
                val existing = localCourses[existingByName]
                val mergedScheds = mergeCourseSchedules(existing.schedules, pc.schedules, tombstoneIds)
                localCourses[existingByName] = existing.copy(
                    teacher = if (existing.teacher.isNullOrBlank()) pc.teacher else existing.teacher,
                    credit = if (existing.credit == null || existing.credit <= 0.0) pc.credit else existing.credit,
                    notes = if (existing.notes.isNullOrBlank()) pc.notes else existing.notes,
                    schedules = mergedScheds
                )
            } else {
                val filteredScheds = pc.schedules.filter { it.id !in tombstoneIds }
                localCourses.add(pc.copy(semesterId = targetSemId, schedules = filteredScheds))
                downloadedCount++
            }
        }

        val consolidatedCourses = org.classflow.data.local.CourseDataManager.consolidateCourses(localCourses).toList()
        localCourses.clear()
        localCourses.addAll(consolidatedCourses)

        // 5. Merge Schedules (Calendar Events)
        for (ps in peerScheds) {
            if (ps.id in tombstoneIds) continue
            val targetSemId = ps.semesterId?.let {
                semesterIdMapping[it] ?: if (localSemesters.any { s -> s.id == it }) it else defaultSemId
            } ?: defaultSemId
            val existingById = localSchedules.indexOfFirst { it.id.equals(ps.id, true) }
            if (existingById >= 0) {
                val local = localSchedules[existingById]
                localSchedules[existingById] = ps.copy(semesterId = targetSemId,
                    excludedDates = (local.excludedDates + ps.excludedDates).distinct().sorted())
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
                if (pe.id in tombstoneIds || pe.scheduleId in tombstoneIds) continue
                if (localExceptions.none { it.id == pe.id }) {
                    localExceptions.add(pe)
                    downloadedCount++
                }
            }
        }

        // 7. Merge Focus Records
        val peerFocusArr = peerSnapJson.optJSONArray("pomodoroRecords") ?: peerSnapJson.optJSONArray("focusRecords")
        if (peerFocusArr != null) {
            val peerRecords = org.classflow.data.local.CourseDataManager.deserializeFocusRecords(peerFocusArr.toString())
            for (pr in peerRecords) {
                if (pr.id in tombstoneIds) continue
                if (localFocusRecords.none { it.id == pr.id }) {
                    localFocusRecords.add(pr)
                    downloadedCount++
                }
            }
        }

        // 8. Merge Study Tasks
        for (pt in peerTasks) {
            if (pt.id in tombstoneIds) continue
            val targetSemId = pt.semesterId?.let { semesterIdMapping[it] ?: it } ?: defaultSemId
            val ptTitle = pt.title.trim()

            val existingById = localStudyTasks.indexOfFirst { it.id == pt.id }
            val existingByTitle = localStudyTasks.indexOfFirst {
                (it.semesterId == targetSemId || (it.semesterId.isNullOrBlank() && targetSemId == defaultSemId)) && it.title.trim() == ptTitle
            }

            if (existingById >= 0) {
                val cur = localStudyTasks[existingById]
                localStudyTasks[existingById] = cur.copy(
                    semesterId = targetSemId,
                    isCompleted = cur.isCompleted || pt.isCompleted,
                    completedMinutes = maxOf(cur.completedMinutes, pt.completedMinutes)
                )
            } else if (existingByTitle >= 0) {
                val cur = localStudyTasks[existingByTitle]
                localStudyTasks[existingByTitle] = cur.copy(
                    semesterId = targetSemId,
                    isCompleted = cur.isCompleted || pt.isCompleted,
                    completedMinutes = maxOf(cur.completedMinutes, pt.completedMinutes)
                )
            } else {
                localStudyTasks.add(pt.copy(semesterId = targetSemId))
                downloadedCount++
            }
        }

        // 9. Merge Timetable Profiles (local wins on id conflict)
        val peerProfilesArr = peerSnapJson.optJSONArray("timetableProfiles")
        if (peerProfilesArr != null) {
            val peerProfiles = runCatching {
                org.classflow.data.local.CourseDataManager.deserializeTimetableProfiles(peerProfilesArr.toString())
            }.getOrElse { emptyList() }
            for (pp in peerProfiles) {
                if (pp.id in tombstoneIds || pp.id.lowercase() in tombstoneIds) continue
                if (localTimetableProfiles.none { it.id.equals(pp.id, ignoreCase = true) }) {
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
    ): List<CourseSchedule> {
        val result = localScheds.filter { it.id !in tombstoneIds && it.id.lowercase() !in tombstoneIds }.toMutableList()
        for (ps in peerScheds) {
            if (ps.id in tombstoneIds || ps.id.lowercase() in tombstoneIds) continue
            val exactIdx = result.indexOfFirst { it.id.equals(ps.id, ignoreCase = true) }
            if (exactIdx >= 0) {
                val cur = result[exactIdx]
                result[exactIdx] = ps.copy(
                    classroom = if (ps.classroom.isNullOrBlank()) cur.classroom else ps.classroom,
                    teacher = if (ps.teacher.isNullOrBlank()) cur.teacher else ps.teacher,
                    customWeeks = if (ps.customWeeks.isEmpty()) cur.customWeeks else ps.customWeeks,
                    customStartTime = ps.customStartTime ?: cur.customStartTime,
                    customEndTime = ps.customEndTime ?: cur.customEndTime
                )
                continue
            }
            val overlapIdx = result.indexOfFirst { it.id != ps.id && it.dayOfWeek == ps.dayOfWeek && maxOf(it.startSection, ps.startSection) <= minOf(it.endSection, ps.endSection) }
            if (overlapIdx >= 0) {
                val cur = result[overlapIdx]
                val mergedWeeks = (cur.customWeeks + ps.customWeeks).distinct().sorted()
                result[overlapIdx] = cur.copy(
                    startSection = minOf(cur.startSection, ps.startSection),
                    endSection = maxOf(cur.endSection, ps.endSection),
                    classroom = if (cur.classroom.isNullOrBlank()) ps.classroom else cur.classroom,
                    customWeeks = if (mergedWeeks.isNotEmpty()) mergedWeeks else cur.customWeeks
                )
            } else {
                result.add(ps)
            }
        }
        return result
    }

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
        put("clientVersion", "1.0.0")
        put("lastUpdated", formatter.format(Date()))
        put("latestSequence", sequence)
        put("latestRevisionFile", revisionFile)
        put("snapshotFile", "snapshots/snapshot.json")
    }

    /**
     * Executes decentralized synchronization adhering to docs/SYNC_PROTOCOL.md.
     * Uses device-isolated paths (devices/{deviceId}/) and snapshot bootstrapping.
     */
    suspend fun executeFullSync(context: Context): Result<SyncResultSummary> {
        org.classflow.automation.AutomationGate.beginSync()
        return try { executeFullSyncInternal(context) } finally { org.classflow.automation.AutomationGate.endSync() }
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
                provider.writeObject(regPath, regBytes)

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
                provider.writeObject("devices/$deviceId/revisions/$revFileName", revBytes)

                // 4. Upload manifest to devices/{deviceId}/device_manifest.json
                val manifestObj = buildDeviceManifest(deviceId, nextSeq, "revisions/$revFileName", isoDateFormatter)
                val manifestBytes = manifestObj.toString(2).toByteArray(Charsets.UTF_8)
                provider.writeObject("devices/$deviceId/device_manifest.json", manifestBytes)

                // 5. Ingest peer revisions/snapshots
                val peerKeys = devicesMap.keys()
                while (peerKeys.hasNext()) {
                    val peerId = peerKeys.next()
                    if (peerId == deviceId) continue
                    peersFound++

                    val peerSnapPath = "devices/$peerId/snapshots/snapshot.json"
                    val peerSnapRead = provider.readObject(peerSnapPath)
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
                        } catch (_: Exception) {}
                    }
                }

                // If downloaded new peer items, re-publish self snapshot immediately so cloud snapshot reflects the merged truth
                if (downloadedCount > 0) {
                    val mergedSeq = nextSeq + 1
                    val updatedSnap = buildDeviceSnapshot(
                        deviceId, mergedSeq, localCourses, localSchedules, localExceptions, localSemesters,
                        localFocusRecords, localStudyTasks, localTombstones, localTimetableProfiles
                    )
                    provider.writeObject(snapPath, updatedSnap.toString(2).toByteArray(Charsets.UTF_8))
                    val mergedRevFile = String.format("%06d_%s.json", mergedSeq, UUID.randomUUID().toString())
                    val mergedRev = buildDeviceRevision(deviceId, mergedSeq, isoDateFormatter)
                    provider.writeObject("devices/$deviceId/revisions/$mergedRevFile", mergedRev.toString(2).toByteArray(Charsets.UTF_8))
                    val mergedManifest = buildDeviceManifest(deviceId, mergedSeq, "revisions/$mergedRevFile", isoDateFormatter)
                    provider.writeObject("devices/$deviceId/device_manifest.json", mergedManifest.toString(2).toByteArray(Charsets.UTF_8))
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
                provider.uploadFile(regPath, regBytes)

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
                provider.uploadFile("devices/$deviceId/revisions/$revFileName", revBytes)

                // 4. Manifest
                val manifestObj = buildDeviceManifest(deviceId, nextSeq, "revisions/$revFileName", isoDateFormatter)
                val manifestBytes = manifestObj.toString(2).toByteArray(Charsets.UTF_8)
                provider.uploadFile("devices/$deviceId/device_manifest.json", manifestBytes)

                // 5. Ingest peers
                val peerKeys = devicesMap.keys()
                while (peerKeys.hasNext()) {
                    val peerId = peerKeys.next()
                    if (peerId == deviceId) continue
                    peersFound++

                    val peerSnapPath = "devices/$peerId/snapshots/snapshot.json"
                    val peerSnapRead = provider.downloadFile(peerSnapPath)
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
                        } catch (_: Exception) {}
                    }
                }

                // If downloaded new peer items, re-publish self snapshot immediately so cloud snapshot reflects the merged truth
                if (downloadedCount > 0) {
                    val mergedSeq = nextSeq + 1
                    val updatedSnap = buildDeviceSnapshot(
                        deviceId, mergedSeq, localCourses, localSchedules, localExceptions, localSemesters,
                        localFocusRecords, localStudyTasks, localTombstones, localTimetableProfiles
                    )
                    provider.uploadFile(snapPath, updatedSnap.toString(2).toByteArray(Charsets.UTF_8))
                    val mergedRevFile = String.format("%06d_%s.json", mergedSeq, UUID.randomUUID().toString())
                    val mergedRev = buildDeviceRevision(deviceId, mergedSeq, isoDateFormatter)
                    provider.uploadFile("devices/$deviceId/revisions/$mergedRevFile", mergedRev.toString(2).toByteArray(Charsets.UTF_8))
                    val mergedManifest = buildDeviceManifest(deviceId, mergedSeq, "revisions/$mergedRevFile", isoDateFormatter)
                    provider.uploadFile("devices/$deviceId/device_manifest.json", mergedManifest.toString(2).toByteArray(Charsets.UTF_8))
                    finalSeq = mergedSeq
                }
            }

            // Save local merged state
            org.classflow.data.local.CourseDataManager.saveCourses(context, localCourses)
            org.classflow.data.local.CourseDataManager.saveSchedules(context, localSchedules)
            org.classflow.data.local.CourseDataManager.saveExceptions(context, localExceptions)
            org.classflow.data.local.CourseDataManager.saveSemesters(context, localSemesters)
            val activeSem = localSemesters.find { it.isCurrent } ?: localSemesters.firstOrNull()
            if (activeSem != null && activeSem.sections.isNotEmpty()) {
                org.classflow.data.local.CourseDataManager.saveSectionTimes(context, activeSem.sections)
            }
            org.classflow.data.local.CourseDataManager.saveFocusRecords(context, localFocusRecords)
            org.classflow.data.local.CourseDataManager.saveStudyTasks(context, localStudyTasks)
            org.classflow.data.local.CourseDataManager.saveTombstones(context, localTombstones)
            org.classflow.data.local.CourseDataManager.saveTimetableProfiles(context, localTimetableProfiles)
            org.classflow.data.local.SettingsManager.setSyncSequence(context, finalSeq)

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
    suspend fun executeForcePullFromCloud(context: Context): Result<SyncResultSummary> {
        org.classflow.automation.AutomationGate.beginSync()
        return try { executeForcePullFromCloudInternal(context) } finally { org.classflow.automation.AutomationGate.endSync() }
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

            // 1. Purge all local tombstones before adopting target snapshot
            org.classflow.data.local.CourseDataManager.saveTombstones(context, emptyList())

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
                if (peerId == deviceId) continue
                val manifestObj = readObjectForProvider("devices/$peerId/device_manifest.json").getOrNull()?.let {
                    runCatching { JSONObject(String(it, Charsets.UTF_8)) }.getOrNull()
                }
                val snapRelPath = manifestObj?.optString("snapshotFile")?.ifBlank { null } ?: "snapshots/snapshot.json"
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
            val scheds = (if (peerSchedsArr != null) org.classflow.data.local.CourseDataManager.deserializeSchedules(peerSchedsArr.toString()) else emptyList())
                .filterNot { it.id.lowercase() in tombstoneIdsLower }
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

            org.classflow.data.local.CourseDataManager.saveCourses(context, courses)
            org.classflow.data.local.CourseDataManager.replaceSchedules(context, scheds)
            org.classflow.data.local.CourseDataManager.saveExceptions(context, exceptions)
            if (semesters.isNotEmpty()) {
                org.classflow.data.local.CourseDataManager.saveSemesters(context, semesters)
                val activeSem = semesters.find { it.isCurrent } ?: semesters.firstOrNull()
                if (activeSem != null && activeSem.sections.isNotEmpty()) {
                    org.classflow.data.local.CourseDataManager.saveSectionTimes(context, activeSem.sections)
                }
            }
            org.classflow.data.local.CourseDataManager.saveFocusRecords(context, focusRecords)
            org.classflow.data.local.CourseDataManager.saveStudyTasks(context, studyTasks)
            org.classflow.data.local.CourseDataManager.saveTombstones(context, targetTombstones)
            val resolvedTimetableProfiles = if (pulledTimetableProfiles.isNotEmpty()) {
                org.classflow.data.local.CourseDataManager.saveTimetableProfiles(context, pulledTimetableProfiles)
                pulledTimetableProfiles
            } else {
                org.classflow.data.local.CourseDataManager.loadTimetableProfiles(context)
            }

            // Publish Android's newly overwritten state directly without merging stale peer snapshots back in.
            devicesMap.put(deviceId, "Android Device (${android.os.Build.MODEL ?: "Phone"})")
            regObj.put("devices", devicesMap)
            writeObjectForProvider("global/device_registry.json", regObj.toString(2).toByteArray(Charsets.UTF_8))

            val snapObj = buildSnapshotObject(
                deviceId = deviceId,
                sequence = nextSeq,
                courses = courses,
                schedules = scheds,
                exceptions = exceptions,
                semesters = semesters,
                focusRecords = focusRecords,
                studyTasks = studyTasks,
                tombstones = targetTombstones,
                timetableProfiles = resolvedTimetableProfiles
            )
            writeObjectForProvider("devices/$deviceId/snapshots/snapshot.json", snapObj.toString(2).toByteArray(Charsets.UTF_8))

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
            writeObjectForProvider("devices/$deviceId/revisions/$revFileName", revObj.toString(2).toByteArray(Charsets.UTF_8))

            val manifestObj = JSONObject().apply {
                put("schemaVersion", 1)
                put("deviceId", deviceId)
                put("deviceName", "Android Device (${android.os.Build.MODEL ?: "Phone"})")
                put("clientVersion", "1.2.0")
                put("lastUpdated", isoDateFormatter.format(Date()))
                put("latestSequence", nextSeq)
                put("latestRevisionFile", "revisions/$revFileName")
                put("snapshotFile", "snapshots/snapshot.json")
            }
            writeObjectForProvider("devices/$deviceId/device_manifest.json", manifestObj.toString(2).toByteArray(Charsets.UTF_8))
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
