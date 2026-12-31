package org.classflow.data.local

import android.content.Context
import android.net.Uri
import org.classflow.data.model.*
import org.json.JSONArray
import org.json.JSONObject
import java.io.*
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.*
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/**
 * Result data container from unpacking a .classflow package or .ics calendar.
 */
data class ClassFlowImportResult(
    val semesters: List<Semester> = emptyList(),
    val courses: List<Course> = emptyList(),
    val schedules: List<CalendarEvent> = emptyList(),
    val exceptions: List<ScheduleException> = emptyList(),
    val settings: Map<String, String> = emptyMap(),
    val formatVersion: Int = 2,
    val studyTasks: List<StudyTask> = emptyList(),
    val focusRecords: List<FocusRecord> = emptyList(),
    val dailyMinutes: Map<String, Int> = emptyMap(),
    val timetableProfiles: List<TimetableProfile> = emptyList(),
    val hasExtendedData: Boolean = false
)

/**
 * Android parity service for packaging and unpacking .classflow PKZip archives
 * and RFC 5545 .ics calendars, matching packages/core-engine ClassFlowBackup.swift.
 */
object ClassFlowBackupManager {
    const val MAX_ARCHIVE_ENTRIES = 4096
    const val MAX_ARCHIVE_ENTRY_BYTES = 16L * 1024 * 1024
    const val MAX_ARCHIVE_TOTAL_BYTES = 32L * 1024 * 1024
    const val MAX_ICS_BYTES = 8 * 1024 * 1024

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        val sb = StringBuilder()
        for (b in digest) {
            sb.append(String.format("%02x", b))
        }
        return sb.toString()
    }

    private fun getIso8601Timestamp(): String {
        val df = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
        df.timeZone = TimeZone.getTimeZone("UTC")
        return df.format(Date())
    }

    // MARK: - Export .classflow ZIP Archive

    fun exportPackageBytes(
        semesters: List<Semester>,
        courses: List<Course>,
        exceptions: List<ScheduleException> = emptyList(),
        settings: Map<String, String> = emptyMap(),
        schedules: List<CalendarEvent> = emptyList(),
        studyTasks: List<StudyTask>? = null,
        focusRecords: List<FocusRecord>? = null,
        dailyMinutes: Map<String, Int>? = null,
        timetableProfiles: List<TimetableProfile>? = null
    ): ByteArray {
        val semestersJson = CourseDataManager.serializeSemesters(semesters)
        val coursesJson = CourseDataManager.serializeCourses(courses)

        // Exceptions JSON
        val exceptionsJson = CourseDataManager.serializeExceptions(exceptions)

        // Settings JSON
        val setObj = JSONObject()
        settings.forEach { (k, v) -> setObj.put(k, v) }
        val settingsJson = setObj.toString()

        val semBytes = semestersJson.toByteArray(StandardCharsets.UTF_8)
        val crsBytes = coursesJson.toByteArray(StandardCharsets.UTF_8)
        val excBytes = exceptionsJson.toByteArray(StandardCharsets.UTF_8)
        val setBytes = settingsJson.toByteArray(StandardCharsets.UTF_8)
        val eventBytes = CourseDataManager.serializeSchedules(schedules).toByteArray(StandardCharsets.UTF_8)

        // Concatenate bytes to compute SHA-256 checksum matching ClassFlowBackup.swift
        val checksumHex = sha256Hex(semBytes + crsBytes + excBytes + eventBytes)

        // Optional Android extras are checksummed separately so macOS/CachyOS still validate the core v2 archive.
        val includeExtras = studyTasks != null || focusRecords != null || dailyMinutes != null || timetableProfiles != null
        val extrasTasks = studyTasks ?: emptyList()
        val extrasFocus = focusRecords ?: emptyList()
        val extrasDaily = dailyMinutes ?: emptyMap()
        val extrasProfiles = timetableProfiles ?: emptyList()
        val taskBytes = if (includeExtras) CourseDataManager.serializeStudyTasks(extrasTasks).toByteArray(StandardCharsets.UTF_8) else null
        val focusBytes = if (includeExtras) CourseDataManager.serializeFocusRecords(extrasFocus).toByteArray(StandardCharsets.UTF_8) else null
        val dailyBytes = if (includeExtras) CourseDataManager.serializeDailyMinutes(extrasDaily).toByteArray(StandardCharsets.UTF_8) else null
        val profileBytes = if (includeExtras) CourseDataManager.serializeTimetableProfiles(extrasProfiles).toByteArray(StandardCharsets.UTF_8) else null

        // Manifest JSON
        val manifestObj = JSONObject()
        manifestObj.put("formatVersion", 2)
        manifestObj.put("appVersion", "2.0.1")
        manifestObj.put("exportedAt", getIso8601Timestamp())
        manifestObj.put("checksum", checksumHex)
        manifestObj.put("semestersCount", semesters.size)
        manifestObj.put("coursesCount", courses.size)
        manifestObj.put("exceptionsCount", exceptions.size)
        manifestObj.put("calendarEventsCount", schedules.size)
        if (includeExtras) {
            val extrasChecksumHex = sha256Hex(taskBytes!! + focusBytes!! + dailyBytes!! + profileBytes!!)
            manifestObj.put("extrasChecksum", extrasChecksumHex)
            manifestObj.put("studyTasksCount", extrasTasks.size)
            manifestObj.put("focusRecordsCount", extrasFocus.size)
            manifestObj.put("timetableProfilesCount", extrasProfiles.size)
        }
        val manifestBytes = manifestObj.toString(2).toByteArray(StandardCharsets.UTF_8)

        val bos = ByteArrayOutputStream()
        ZipOutputStream(bos).use { zos ->
            fun writeEntry(name: String, data: ByteArray) {
                val entry = ZipEntry(name).apply { time = 0L }
                zos.putNextEntry(entry)
                zos.write(data)
                zos.closeEntry()
            }
            writeEntry("manifest.json", manifestBytes)
            writeEntry("semesters.json", semBytes)
            writeEntry("courses.json", crsBytes)
            writeEntry("exceptions.json", excBytes)
            writeEntry("settings.json", setBytes)
            writeEntry("calendarEvents.json", eventBytes)
            if (includeExtras) {
                writeEntry("studyTasks.json", taskBytes!!)
                writeEntry("focusRecords.json", focusBytes!!)
                writeEntry("dailyMinutes.json", dailyBytes!!)
                writeEntry("timetableProfiles.json", profileBytes!!)
            }
        }
        return bos.toByteArray()
    }

    // MARK: - Import .classflow ZIP Archive

    fun importPackageZip(
        inputStream: InputStream,
        maxEntries: Int = MAX_ARCHIVE_ENTRIES,
        maxEntryBytes: Long = MAX_ARCHIVE_ENTRY_BYTES,
        maxTotalBytes: Long = MAX_ARCHIVE_TOTAL_BYTES
    ): ClassFlowImportResult {
        val entryMap = mutableMapOf<String, ByteArray>()
        val seenNames = mutableSetOf<String>()
        val keepNames = setOf(
            "manifest.json", "semesters.json", "courses.json",
            "exceptions.json", "settings.json", "calendarEvents.json",
            "studyTasks.json", "focusRecords.json", "dailyMinutes.json", "timetableProfiles.json"
        )
        var entryCount = 0
        var totalBytes = 0L
        ZipInputStream(inputStream).use { zis ->
            var entry: ZipEntry? = zis.nextEntry
            while (entry != null) {
                if (++entryCount > maxEntries) {
                    throw IllegalArgumentException("备份包条目数超过上限 ($maxEntries)")
                }
                val name = entry.name
                if (!seenNames.add(name)) {
                    throw IllegalArgumentException("备份包包含重复条目: $name")
                }
                if (entry.method == ZipEntry.STORED && entry.size >= 0 && entry.compressedSize >= 0 && entry.size != entry.compressedSize) {
                    throw IllegalArgumentException("备份包 STORE 条目大小不一致: $name")
                }
                val keep = name in keepNames
                val out = if (keep) ByteArrayOutputStream() else null
                val buffer = ByteArray(8192)
                val crc = CRC32()
                var readTotal = 0L
                while (true) {
                    val n = zis.read(buffer)
                    if (n <= 0) break
                    readTotal += n
                    if (readTotal > maxEntryBytes) {
                        throw IllegalArgumentException("备份包条目过大: $name")
                    }
                    // Include bytes already read in the current entry so multiple near-limit
                    // entries cannot bypass the cumulative cap.
                    if (totalBytes + readTotal > maxTotalBytes) {
                        throw IllegalArgumentException("备份包解压体积超过上限")
                    }
                    crc.update(buffer, 0, n)
                    out?.write(buffer, 0, n)
                }
                totalBytes += readTotal
                if (entry.size >= 0 && readTotal != entry.size) {
                    throw IllegalArgumentException("备份包条目长度不一致: $name")
                }
                if (entry.crc >= 0 && crc.value != entry.crc) {
                    throw IllegalArgumentException("备份包条目 CRC 校验失败: $name")
                }
                if (out != null) entryMap[name] = out.toByteArray()
                zis.closeEntry()
                entry = zis.nextEntry
            }
        }

        val manifestData = entryMap["manifest.json"]
            ?: throw IllegalArgumentException("缺失 manifest.json，非合法 ClassFlow 备份包")
        val manifestObj = JSONObject(String(manifestData, StandardCharsets.UTF_8))
        val version = manifestObj.getInt("formatVersion")
        require(version in 1..2) { "不支持的备份版本：$version" }
        val expectedChecksum = manifestObj.getString("checksum")
        val semBytes = requireNotNull(entryMap["semesters.json"]) { "缺失 semesters.json" }
        val crsBytes = requireNotNull(entryMap["courses.json"]) { "缺失 courses.json" }
        val excBytes = requireNotNull(entryMap["exceptions.json"]) { "缺失 exceptions.json" }
        val eventBytes = if (version == 2) requireNotNull(entryMap["calendarEvents.json"]) { "缺失 calendarEvents.json" } else "[]".toByteArray()
        val actualChecksum = sha256Hex(semBytes + crsBytes + excBytes + if (version == 2) eventBytes else byteArrayOf())
        require(expectedChecksum.equals(actualChecksum, ignoreCase = true)) { "备份校验失败，未导入数据" }

        val semesters = if (semBytes.isNotEmpty()) {
            CourseDataManager.deserializeSemesters(String(semBytes, StandardCharsets.UTF_8), strict = true)
        } else emptyList()

        val courses = if (crsBytes.isNotEmpty()) {
            CourseDataManager.deserializeCourses(String(crsBytes, StandardCharsets.UTF_8), strict = true)
        } else emptyList()

        val settings = mutableMapOf<String, String>()
        val setBytes = entryMap["settings.json"]
        if (setBytes != null && setBytes.isNotEmpty()) {
            try {
                val setObj = JSONObject(String(setBytes, StandardCharsets.UTF_8))
                val keys = setObj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    settings[k] = setObj.optString(k)
                }
            } catch (_: Exception) {}
        }

        val calendarEvents = CourseDataManager.deserializeSchedules(String(eventBytes, StandardCharsets.UTF_8), strict = true)
        val exceptions = CourseDataManager.deserializeExceptions(String(excBytes, StandardCharsets.UTF_8), strict = true)
        require(calendarEvents.size == JSONArray(String(eventBytes, StandardCharsets.UTF_8)).length() &&
            exceptions.size == JSONArray(String(excBytes, StandardCharsets.UTF_8)).length()) { "备份业务数据无法完整读取" }
        if (manifestObj.has("semestersCount") || version >= 2) {
            require(manifestObj.optInt("semestersCount", -1) == semesters.size) { "学期数量不匹配" }
        }
        if (manifestObj.has("coursesCount") || version >= 2) {
            require(manifestObj.optInt("coursesCount", -1) == courses.size) { "课程数量不匹配" }
        }
        if (manifestObj.has("exceptionsCount") || version >= 2) {
            require(manifestObj.optInt("exceptionsCount", -1) == exceptions.size) { "调课记录数量不匹配" }
        }
        require(version != 2 || manifestObj.optInt("calendarEventsCount", -1) == calendarEvents.size) { "日程系列数量不匹配" }
        val taskBytes = entryMap["studyTasks.json"]
        val focusBytesImport = entryMap["focusRecords.json"]
        val dailyBytesImport = entryMap["dailyMinutes.json"]
        val profileBytesImport = entryMap["timetableProfiles.json"]
        val extrasPresent = taskBytes != null && focusBytesImport != null && dailyBytesImport != null && profileBytesImport != null
        val extrasDeclared = manifestObj.has("extrasChecksum")
        require(extrasDeclared == extrasPresent) { if (extrasDeclared) "备份扩展数据缺失" else "备份扩展数据未声明校验值" }
        if (extrasDeclared) {
            val expectedExtras = manifestObj.optString("extrasChecksum", "")
            require(expectedExtras.isNotEmpty()) { "备份扩展数据缺失" }
            val actualExtras = sha256Hex(taskBytes!! + focusBytesImport!! + dailyBytesImport!! + profileBytesImport!!)
            require(expectedExtras.equals(actualExtras, ignoreCase = true)) { "备份扩展数据校验失败，未导入数据" }
        }
        val studyTasks = if (extrasPresent) {
            CourseDataManager.deserializeStudyTasks(String(taskBytes!!, StandardCharsets.UTF_8), strict = true)
        } else emptyList()
        val focusRecords = if (extrasPresent) {
            CourseDataManager.deserializeFocusRecords(String(focusBytesImport!!, StandardCharsets.UTF_8), strict = true)
        } else emptyList()
        val dailyMinutes = if (extrasPresent) {
            CourseDataManager.deserializeDailyMinutes(String(dailyBytesImport!!, StandardCharsets.UTF_8))
        } else emptyMap()
        val timetableProfiles = if (extrasPresent) {
            CourseDataManager.deserializeTimetableProfiles(String(profileBytesImport!!, StandardCharsets.UTF_8))
        } else emptyList()
        if (extrasPresent) {
            if (manifestObj.has("studyTasksCount")) {
                require(manifestObj.optInt("studyTasksCount", -1) == studyTasks.size) { "待办数量不匹配" }
            }
            if (manifestObj.has("focusRecordsCount")) {
                require(manifestObj.optInt("focusRecordsCount", -1) == focusRecords.size) { "专注记录数量不匹配" }
            }
            if (manifestObj.has("timetableProfilesCount")) {
                require(manifestObj.optInt("timetableProfilesCount", -1) == timetableProfiles.size) { "作息方案数量不匹配" }
            }
        }
        return ClassFlowImportResult(
            semesters = semesters,
            courses = courses,
            schedules = calendarEvents,
            exceptions = exceptions,
            settings = settings,
            formatVersion = version,
            studyTasks = studyTasks,
            focusRecords = focusRecords,
            dailyMinutes = dailyMinutes,
            timetableProfiles = timetableProfiles,
            hasExtendedData = extrasPresent
        )
    }

    // MARK: - Import RFC 5545 .ics Calendar

    private fun unfoldIcsLines(rawLines: List<String>): List<String> {
        val unfolded = mutableListOf<String>()
        for (line in rawLines) {
            if ((line.startsWith(" ") || line.startsWith("\t")) && unfolded.isNotEmpty()) {
                unfolded[unfolded.lastIndex] = unfolded.last() + line.drop(1)
            } else {
                unfolded.add(line)
            }
        }
        return unfolded
    }

    private data class IcsProperty(val name: String, val params: Map<String, String>, val value: String)

    private fun splitIcsProperty(line: String): IcsProperty? {
        var inQuotes = false
        var colon = -1
        for (i in line.indices) {
            val c = line[i]
            if (c == '"') inQuotes = !inQuotes
            else if (c == ':' && !inQuotes) { colon = i; break }
        }
        if (colon < 0) return null
        val head = line.substring(0, colon)
        val value = line.substring(colon + 1).trim()
        val parts = head.split(';')
        val name = parts.firstOrNull()?.trim()?.uppercase() ?: return null
        val params = HashMap<String, String>()
        for (part in parts.drop(1)) {
            val eq = part.indexOf('=')
            if (eq <= 0) continue
            params[part.substring(0, eq).trim().uppercase()] = part.substring(eq + 1).trim('"')
        }
        return IcsProperty(name, params, value)
    }

    internal fun unescapeIcsText(value: String): String {
        if ('\\' !in value) return value
        val sb = StringBuilder(value.length)
        var i = 0
        while (i < value.length) {
            val c = value[i]
            if (c == '\\' && i + 1 < value.length) {
                when (val next = value[i + 1]) {
                    'n', 'N' -> sb.append('\n')
                    ',' -> sb.append(',')
                    ';' -> sb.append(';')
                    '\\' -> sb.append('\\')
                    else -> {
                        sb.append('\\')
                        sb.append(next)
                    }
                }
                i += 2
            } else {
                sb.append(c)
                i++
            }
        }
        return sb.toString()
    }

    internal fun escapeIcsText(value: String): String = buildString(value.length) {
        for (c in value) {
            when (c) {
                '\\' -> append("\\\\")
                ';' -> append("\\;")
                ',' -> append("\\,")
                '\n' -> append("\\n")
                '\r' -> Unit
                else -> append(c)
            }
        }
    }

    private fun parseIcsDateTime(value: String, tzid: String?, defaultZone: ZoneId): ZonedDateTime? {
        var raw = value.trim()
        val isUtc = raw.endsWith("Z", ignoreCase = true)
        if (isUtc) raw = raw.dropLast(1)
        val digits = raw.filter { it.isDigit() }
        if (digits.length < 8) return null
        return runCatching {
            val year = digits.substring(0, 4).toInt()
            val month = digits.substring(4, 6).toInt()
            val day = digits.substring(6, 8).toInt()
            val hour = if (digits.length >= 10) digits.substring(8, 10).toInt() else 0
            val minute = if (digits.length >= 12) digits.substring(10, 12).toInt() else 0
            val second = if (digits.length >= 14) digits.substring(12, 14).toInt() else 0
            val local = java.time.LocalDateTime.of(year, month, day, hour, minute, second)
            val zone = when {
                isUtc -> ZoneOffset.UTC
                !tzid.isNullOrBlank() -> runCatching { ZoneId.of(tzid) }.getOrNull() ?: defaultZone
                else -> defaultZone
            }
            local.atZone(zone)
        }.getOrNull()
    }

    private fun formatClock(value: ZonedDateTime): String =
        String.format(Locale.US, "%02d:%02d", value.hour, value.minute)

    private fun extractIcsTeacher(description: String?): String? {
        if (description.isNullOrBlank()) return null
        val match = Regex("(?:任课教师|教师)\\s*[:：]\\s*([^\\n]+)").find(description) ?: return null
        return match.groupValues.getOrNull(1)?.trim()?.takeIf { it.isNotEmpty() }
    }

    private data class ParsedIcsEvent(
        val uid: String,
        val summary: String,
        val location: String?,
        val description: String?,
        val date: String,
        val endDate: String?,
        val startTime: String,
        val endTime: String,
        val dayOfWeek: Int,
        val isAllDay: Boolean,
        val rrule: String?
    )

    private data class IcsRruleInfo(
        val frequency: String = "none",
        val intervalWeeks: Int = 1,
        val customDaysOfWeek: List<Int> = emptyList(),
        val endRepeatType: String = "never",
        val endRepeatUntil: String? = null,
        val endRepeatCount: Int? = null
    )

    private fun parseIcsRrule(raw: String?, startDayOfWeek: Int): IcsRruleInfo {
        if (raw.isNullOrBlank()) return IcsRruleInfo()
        val parts = raw.split(';').mapNotNull { part ->
            val eq = part.indexOf('=')
            if (eq <= 0) null else part.substring(0, eq).trim().uppercase() to part.substring(eq + 1).trim()
        }.toMap()
        val frequency = when (parts["FREQ"]?.uppercase()) {
            "DAILY" -> "daily"
            "WEEKLY" -> "weekly"
            "MONTHLY" -> "monthly"
            else -> "none"
        }
        val dayMap = mapOf("MO" to 1, "TU" to 2, "WE" to 3, "TH" to 4, "FR" to 5, "SA" to 6, "SU" to 7)
        val byDay = parts["BYDAY"]?.split(',')?.mapNotNull { token ->
            dayMap[token.takeLast(2).uppercase()]
        }?.filter { it in 1..7 }?.distinct()?.sorted().orEmpty()
        val interval = (parts["INTERVAL"]?.toIntOrNull() ?: 1).coerceIn(1, 52)
        val untilRaw = parts["UNTIL"]?.filter { it.isDigit() }.orEmpty()
        val until = if (untilRaw.length >= 8) {
            "${untilRaw.substring(0, 4)}-${untilRaw.substring(4, 6)}-${untilRaw.substring(6, 8)}"
        } else null
        val count = parts["COUNT"]?.toIntOrNull()?.coerceAtLeast(1)
        return IcsRruleInfo(
            frequency = frequency,
            intervalWeeks = if (frequency == "weekly") interval else 1,
            customDaysOfWeek = if (frequency == "weekly" && byDay.isNotEmpty() && byDay != listOf(startDayOfWeek)) byDay else emptyList(),
            endRepeatType = when {
                until != null -> "untilDate"
                count != null -> "count"
                else -> "never"
            },
            endRepeatUntil = until,
            endRepeatCount = if (until == null) count else null
        )
    }

    private fun isIcsCourseEvent(event: ParsedIcsEvent): Boolean {
        val description = event.description.orEmpty()
        if (description.contains("任课教师")) return true
        if (description.contains("周次:") || description.contains("周次：")) return true
        if (Regex("(^|\\n)\\s*教师\\s*[:：]").containsMatchIn(description) && description.contains("节)")) return true
        // A bare "课" in the title (党课/网课/听课记录 etc.) is not enough evidence of a course; without
        // course metadata the entry stays a standalone calendar event.
        return false
    }

    private fun expandCourseRruleDates(
        event: ParsedIcsEvent,
        semesterStartDate: String,
        totalWeeks: Int
    ): List<String> {
        val startDate = parseSemesterDate(event.date) ?: return listOf(event.date)
        val semesterStart = parseSemesterDate(semesterStartDate) ?: return listOf(event.date)
        val rule = parseIcsRrule(event.rrule, event.dayOfWeek)
        if (rule.frequency == "none") return listOf(event.date)
        val firstMonday = semesterStart.minusDays((semesterStart.dayOfWeek.value - 1).toLong())
        val lastDate = firstMonday.plusWeeks(totalWeeks.coerceAtLeast(1).toLong()).minusDays(1)
        val until = if (rule.endRepeatType == "untilDate") parseSemesterDate(rule.endRepeatUntil) else null
        val maxCount = if (rule.endRepeatType == "count") rule.endRepeatCount ?: 0 else Int.MAX_VALUE
        if (maxCount <= 0) return emptyList()
        val baseWeek = icsWeekIndex(semesterStartDate, event.date) ?: 1
        val days = rule.customDaysOfWeek.ifEmpty { listOf(event.dayOfWeek) }
        val out = mutableListOf<String>()
        var cursor = if (rule.endRepeatType != "count" && startDate.isBefore(firstMonday)) firstMonday else startDate
        var steps = 0
        val maxSteps = 365 * 20
        while (steps++ < maxSteps && !cursor.isAfter(lastDate) && (until == null || !cursor.isAfter(until))) {
            val week = icsWeekIndex(semesterStartDate, cursor.toString()) ?: baseWeek
            val matches = when (rule.frequency) {
                "daily" -> true
                "weekly" -> cursor.dayOfWeek.value in days &&
                    (rule.intervalWeeks <= 1 || Math.floorMod(week - baseWeek, rule.intervalWeeks) == 0)
                "monthly" -> cursor.dayOfMonth == startDate.dayOfMonth
                else -> false
            }
            if (matches) {
                if (out.size >= maxCount) break
                out.add(cursor.toString())
            }
            cursor = cursor.plusDays(1)
        }
        return out
    }

    private fun icsWeekIndex(semesterStartDate: String, dateStr: String): Int? {
        val start = parseSemesterDate(semesterStartDate) ?: return null
        val date = parseSemesterDate(dateStr) ?: return null
        val firstMonday = start.minusDays((start.dayOfWeek.value - 1).toLong())
        val targetMonday = date.minusDays((date.dayOfWeek.value - 1).toLong())
        return (java.time.temporal.ChronoUnit.DAYS.between(firstMonday, targetMonday) / 7L).toInt() + 1
    }

    fun importICS(
        inputStream: InputStream,
        targetZone: ZoneId = ZoneId.systemDefault(),
        semesterStartDate: String? = null,
        totalWeeks: Int = 20,
        semesterId: String? = null,
        semesterSections: List<SectionTime> = emptyList()
    ): ClassFlowImportResult {
        val bytesOut = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        var total = 0
        while (true) {
            val read = inputStream.read(buffer)
            if (read < 0) break
            total += read
            if (total > MAX_ICS_BYTES) {
                throw IllegalArgumentException("ICS 文件体积超过上限")
            }
            bytesOut.write(buffer, 0, read)
        }
        val lines = unfoldIcsLines(String(bytesOut.toByteArray(), StandardCharsets.UTF_8).lineSequence().toList())
        val schedules = CalendarEventICSMetadata.eventsFromUnfoldedLines(lines).toMutableList()
        val parsedEvents = mutableListOf<ParsedIcsEvent>()

        var inVEvent = false
        var inAlarm = false
        var nativeCalendarEvent = false
        var summary = ""
        var location: String? = null
        var description: String? = null
        var dtStartLine = ""
        var dtEndLine = ""
        var uid = ""
        var rrule: String? = null

        for (rawLine in lines) {
            val line = rawLine.trim()
            if (line.equals("BEGIN:VEVENT", ignoreCase = true)) {
                inVEvent = true
                inAlarm = false
                nativeCalendarEvent = false
                summary = ""
                location = null
                description = null
                dtStartLine = ""
                dtEndLine = ""
                uid = UUID.randomUUID().toString()
                rrule = null
                continue
            }
            if (line.equals("END:VEVENT", ignoreCase = true)) {
                if (inVEvent && !nativeCalendarEvent && summary.isNotEmpty() && dtStartLine.isNotEmpty()) {
                    val startProp = splitIcsProperty(dtStartLine)
                    val endProp = dtEndLine.takeIf { it.isNotBlank() }?.let(::splitIcsProperty)
                    val start = startProp?.let { parseIcsDateTime(it.value, it.params["TZID"], targetZone) }
                    if (start != null) {
                        val startLocal = start.withZoneSameInstant(targetZone)
                        val isDateOnly = startProp.params["VALUE"]?.equals("DATE", true) == true ||
                            startProp.value.trim().filter { it.isDigit() }.length <= 8
                        val end = endProp?.let { parseIcsDateTime(it.value, it.params["TZID"], targetZone) }
                        val endLocal = end?.withZoneSameInstant(targetZone)
                        val startDate = startLocal.toLocalDate()
                        val endDate = when {
                            endLocal == null -> null
                            isDateOnly -> endLocal.toLocalDate().minusDays(1).takeIf { it.isAfter(startDate) }?.toString()
                            else -> endLocal.toLocalDate().takeIf { it.isAfter(startDate) }?.toString()
                        }
                        val startClock = if (isDateOnly) "00:00" else formatClock(startLocal)
                        val endClock = when {
                            isDateOnly -> "23:59"
                            endLocal != null -> formatClock(endLocal)
                            else -> "09:35"
                        }
                        parsedEvents.add(
                            ParsedIcsEvent(
                                uid = uid.ifBlank { UUID.randomUUID().toString() },
                                summary = summary.trim(),
                                location = location,
                                description = description,
                                date = startDate.toString(),
                                endDate = endDate,
                                startTime = startClock,
                                endTime = endClock,
                                dayOfWeek = startDate.dayOfWeek.value,
                                isAllDay = isDateOnly,
                                rrule = rrule
                            )
                        )
                    }
                }
                inVEvent = false
                inAlarm = false
                continue
            }
            if (!inVEvent) continue
            if (line.equals("BEGIN:VALARM", ignoreCase = true)) {
                inAlarm = true
                continue
            }
            if (line.equals("END:VALARM", ignoreCase = true)) {
                inAlarm = false
                continue
            }
            // VALARM has its own DESCRIPTION/TRIGGER lines; never let them overwrite VEVENT metadata.
            if (inAlarm) continue
            if (line.equals("X-CLASSFLOW-SOURCE:CALENDAR_EVENT", ignoreCase = true)) {
                nativeCalendarEvent = true
                continue
            }
            val prop = splitIcsProperty(line) ?: continue
            when (prop.name) {
                "UID" -> uid = prop.value.trim()
                "SUMMARY" -> summary = unescapeIcsText(prop.value)
                "LOCATION" -> location = unescapeIcsText(prop.value).ifEmpty { null }
                "DESCRIPTION" -> description = unescapeIcsText(prop.value).ifEmpty { null }
                "DTSTART" -> dtStartLine = line
                "DTEND" -> dtEndLine = line
                "RRULE" -> rrule = prop.value.trim()
            }
        }

        val courses = mutableListOf<Course>()
        val colors = listOf("#4F46E5", "#0D9488", "#0284C7", "#E11D48", "#D97706", "#059669", "#7C3AED")
        var colorIdx = 0
        val groupedCourses = LinkedHashMap<String, MutableList<ParsedIcsEvent>>()
        for (event in parsedEvents) {
            val isCourse = isIcsCourseEvent(event)
            if (isCourse) {
                val key = "${event.summary.trim()}_${event.dayOfWeek}_${event.startTime}_${event.endTime}_${event.isAllDay}"
                groupedCourses.getOrPut(key) { mutableListOf() }.add(event)
            } else {
                val rule = parseIcsRrule(event.rrule, event.dayOfWeek)
                schedules.add(
                    CalendarEvent(
                        id = CourseDataManager.ensureValidUuid(event.uid),
                        calendarId = UUID.randomUUID().toString(),
                        semesterId = semesterId,
                        title = event.summary,
                        startTime = event.startTime,
                        endTime = event.endTime,
                        isAllDay = event.isAllDay,
                        location = event.location,
                        description = event.description,
                        color = "#039BE5",
                        frequency = rule.frequency,
                        intervalWeeks = rule.intervalWeeks,
                        customDaysOfWeek = rule.customDaysOfWeek,
                        endRepeatType = rule.endRepeatType,
                        endRepeatUntil = rule.endRepeatUntil,
                        endRepeatCount = rule.endRepeatCount,
                        startDate = event.date,
                        endDate = event.endDate,
                        reminderConfigured = null
                    )
                )
            }
        }

        val safeTotalWeeks = maxOf(1, totalWeeks)
        for ((_, cluster) in groupedCourses) {
            val first = cluster.first()
            val activeWeeks = if (semesterStartDate != null) {
                cluster.flatMap { event ->
                    if (event.rrule.isNullOrBlank()) listOf(event.date)
                    else expandCourseRruleDates(event, semesterStartDate, safeTotalWeeks)
                }.mapNotNull { icsWeekIndex(semesterStartDate, it) }
                    .filter { it in 1..safeTotalWeeks }.distinct().sorted()
            } else emptyList()
            if (semesterStartDate != null && activeWeeks.isEmpty()) continue
            val pattern = when {
                semesterStartDate == null -> WeekPatternRules.CanonicalWeekPattern(WeekPatternType.ALL, 1, safeTotalWeeks, emptyList())
                activeWeeks == (1..safeTotalWeeks).toList() -> WeekPatternRules.CanonicalWeekPattern(WeekPatternType.ALL, 1, safeTotalWeeks, emptyList())
                else -> WeekPatternRules.CanonicalWeekPattern(WeekPatternType.CUSTOM, activeWeeks.first(), activeWeeks.last(), activeWeeks)
            }
            val startSec = semesterSections.firstOrNull { it.startTime == first.startTime }?.section?.coerceIn(1, 60) ?: 1
            val endSec = semesterSections.firstOrNull { it.endTime == first.endTime }?.section?.coerceIn(startSec, 60) ?: startSec
            val courseId = UUID.randomUUID().toString()
            val teacherName = extractIcsTeacher(first.description)
            courses.add(
                Course(
                    id = courseId,
                    semesterId = semesterId ?: "sem_1",
                    name = first.summary.trim(),
                    teacher = teacherName,
                    color = colors[colorIdx % colors.size],
                    notes = first.description,
                    schedules = listOf(
                        CourseSchedule(
                            id = UUID.randomUUID().toString(),
                            courseId = courseId,
                            dayOfWeek = first.dayOfWeek.coerceIn(1, 7),
                            startSection = startSec,
                            endSection = maxOf(startSec, endSec),
                            classroom = first.location,
                            teacher = teacherName,
                            weekPattern = pattern.type,
                            customWeeks = pattern.customWeeks,
                            customStartTime = first.startTime,
                            customEndTime = first.endTime,
                            startWeek = pattern.startWeek,
                            endWeek = pattern.endWeek
                        )
                    )
                )
            )
            colorIdx++
        }

        return ClassFlowImportResult(
            courses = courses,
            schedules = schedules.distinctBy { it.id.lowercase() }
        )
    }

    // MARK: - Export RFC 5545 .ics Calendar

    private fun safeZone(zoneId: String?): ZoneId =
        runCatching { ZoneId.of(zoneId?.takeIf { it.isNotBlank() } ?: "Asia/Shanghai") }
            .getOrDefault(ZoneId.of("Asia/Shanghai"))

    private fun icsOffset(offset: ZoneOffset): String {
        val total = offset.totalSeconds
        val sign = if (total < 0) "-" else "+"
        val abs = kotlin.math.abs(total)
        return String.format(Locale.US, "%s%02d%02d", sign, abs / 3600, (abs % 3600) / 60)
    }

    private fun parseSemesterDate(date: String?): java.time.LocalDate? =
        runCatching { java.time.LocalDate.parse(date?.take(10)) }.getOrNull()

    private fun vtimezoneLines(
        zoneId: String,
        startDate: String? = null,
        endDate: String? = null
    ): List<String> {
        val zone = safeZone(zoneId)
        val rules = zone.rules
        val startDay = parseSemesterDate(startDate) ?: java.time.LocalDate.of(2026, 1, 1)
        val endDay = parseSemesterDate(endDate) ?: startDay.plusDays(1)
        val startInstant = startDay.atStartOfDay(zone).toInstant().plusSeconds(12 * 3600)
        val endInstant = endDay.atStartOfDay(zone).toInstant().plusSeconds(36 * 3600)
        val transitions = mutableListOf<java.time.Instant>()
        var cursor = startInstant.minusSeconds(86400)
        for (i in 0 until 8) {
            val transition = rules.nextTransition(cursor) ?: break
            val instant = transition.instant
            if (instant.isAfter(startInstant.minusSeconds(86400)) && instant.isBefore(endInstant)) {
                transitions.add(instant)
            }
            cursor = instant.plusSeconds(1)
            if (cursor.isAfter(endInstant)) break
        }

        val lines = mutableListOf(
            "BEGIN:VTIMEZONE",
            "TZID:${zone.id}",
            "X-LIC-LOCATION:${zone.id}"
        )
        val nameFormatter = DateTimeFormatter.ofPattern("zzz", Locale.US)
        fun appendComponent(kind: String, from: ZoneOffset, to: ZoneOffset, name: String, dtstart: String) {
            lines += "BEGIN:$kind"
            lines += "TZOFFSETFROM:${icsOffset(from)}"
            lines += "TZOFFSETTO:${icsOffset(to)}"
            lines += "TZNAME:$name"
            lines += "DTSTART:$dtstart"
            lines += "END:$kind"
        }

        val initialOffset = rules.getOffset(startInstant)
        val initialKind = if (rules.isDaylightSavings(startInstant)) "DAYLIGHT" else "STANDARD"
        val initialName = startInstant.atZone(zone).format(nameFormatter).ifBlank { initialKind }
        appendComponent(initialKind, initialOffset, initialOffset, initialName, "19700101T000000")

        val stampFormatter = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss", Locale.US)
        var previousOffset = initialOffset
        for (instant in transitions) {
            val after = instant.plusSeconds(120)
            val nextOffset = rules.getOffset(after)
            if (nextOffset == previousOffset) continue
            val kind = if (rules.isDaylightSavings(after)) "DAYLIGHT" else "STANDARD"
            val name = after.atZone(zone).format(nameFormatter).ifBlank { kind }
            // DTSTART uses the local wall time at the transition (computed from the old offset).
            val localTransition = java.time.LocalDateTime.ofInstant(instant, ZoneOffset.UTC)
                .plusSeconds(previousOffset.totalSeconds.toLong())
            appendComponent(kind, previousOffset, nextOffset, name, localTransition.format(stampFormatter))
            previousOffset = nextOffset
        }
        lines += "END:VTIMEZONE"
        return lines
    }

    fun generateICSCalendar(
        occurrences: List<TimelineItem>,
        schedules: List<CalendarEvent>,
        semester: Semester? = null
    ): String {
        val sb = StringBuilder()
        sb.append("BEGIN:VCALENDAR\r\n")
        sb.append("VERSION:2.0\r\n")
        sb.append("PRODID:-//ClassFlow//Native Timetable & Calendar//CN\r\n")
        sb.append("CALSCALE:GREGORIAN\r\n")
        val tzid = semester?.let { safeZone(it.timeZone).id }
        if (tzid != null) {
            vtimezoneLines(tzid, semester.startDate, semester.endDate).forEach { sb.append(it).append("\r\n") }
        }
        CalendarEventICSMetadata.lines(schedules).forEach { sb.append(it).append("\r\n") }

        val dfStamp = SimpleDateFormat("yyyyMMdd'T'HHmmss'Z'", Locale.US)
        dfStamp.timeZone = TimeZone.getTimeZone("UTC")
        val dtStamp = dfStamp.format(Date())

        val eventById = schedules.associateBy { it.id.lowercase() }
        for (item in occurrences) {
            if (item.status == OccurrenceStatus.CANCELLED) continue
            val event = item.calendarEventId?.lowercase()?.let { eventById[it] }
            if (event != null && (item.recurrenceOriginDate ?: item.date) in event.excludedDates) continue
            sb.append("BEGIN:VEVENT\r\n")
            if (item.calendarEventId != null) sb.append("X-CLASSFLOW-SOURCE:CALENDAR_EVENT\r\n")
            sb.append("UID:${item.id}@classflow.org\r\n")
            sb.append("DTSTAMP:$dtStamp\r\n")
            sb.append("SUMMARY:${escapeIcsText(item.title)}\r\n")
            item.location?.takeIf { it.isNotEmpty() }?.let { sb.append("LOCATION:${escapeIcsText(it)}\r\n") }
            val descParts = mutableListOf<String>()
            item.notes?.let { descParts.add(it) }
            item.teacher?.let { descParts.add("任课教师：$it") }
            if (item.credit != null && item.credit > 0) {
                val cr = if (item.credit % 1.0 == 0.0) "${item.credit.toInt()} 学分" else "${item.credit} 学分"
                descParts.add("学分：$cr")
            }
            descParts.add("周次: 第 ${item.weekNumber.coerceAtLeast(1)} 周 (第 ${item.startSection}-${item.endSection} 节)")
            sb.append("DESCRIPTION:${escapeIcsText(descParts.joinToString("\n"))}\r\n")

            val dateClean = (item.date ?: "2026-10-14").replace("-", "")
            val startClean = (item.startTime ?: "08:00").replace(":", "") + "00"
            val endClean = (item.endTime ?: "09:35").replace(":", "") + "00"
            if (tzid != null) {
                sb.append("DTSTART;TZID=$tzid:${dateClean}T$startClean\r\n")
                sb.append("DTEND;TZID=$tzid:${dateClean}T$endClean\r\n")
            } else {
                sb.append("DTSTART:${dateClean}T$startClean\r\n")
                sb.append("DTEND:${dateClean}T$endClean\r\n")
            }
            val alertMinutes = if (item.calendarEventId == null) 15 else event?.alertMinutes
            if (alertMinutes != null && alertMinutes >= 0 && event?.reminderConfigured != false) {
                sb.append("BEGIN:VALARM\r\n")
                sb.append("ACTION:DISPLAY\r\n")
                sb.append("DESCRIPTION:${escapeIcsText(item.title)}\r\n")
                sb.append("TRIGGER:-PT${alertMinutes}M\r\n")
                sb.append("END:VALARM\r\n")
            }
            sb.append("END:VEVENT\r\n")
        }

        sb.append("END:VCALENDAR\r\n")
        return sb.toString()
    }

    /** Projects every active teaching week; showNonCurrentWeekCourses=false skips ghost weeks. */
    fun generateSemesterICSCalendar(
        semester: Semester,
        courses: List<Course>,
        schedules: List<CalendarEvent>,
        sectionTimes: List<SectionTime> = semester.sections,
        exceptions: List<ScheduleException> = emptyList(),
        currentWeek: Int = TimelineProjection.calculateCurrentWeek(semester.startDate, semester.totalWeeks, timeZoneId = semester.timeZone)
    ): String {
        val totalWeeks = semester.totalWeeks.coerceAtLeast(1)
        val occurrences = mutableListOf<TimelineItem>()
        for (week in 1..totalWeeks) {
            occurrences += TimelineProjection.projectOccurrences(
                courses = courses,
                schedules = schedules,
                selectedWeek = week,
                currentWeek = currentWeek,
                sectionTimes = sectionTimes,
                totalWeeks = totalWeeks,
                showNonCurrentWeekCourses = false,
                semesterStartDate = semester.startDate,
                exceptions = exceptions
            )
        }
        return generateICSCalendar(occurrences.distinctBy { it.id }, schedules, semester)
    }
}
