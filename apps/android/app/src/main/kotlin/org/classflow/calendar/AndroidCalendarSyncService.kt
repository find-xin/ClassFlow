package org.classflow.calendar

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CalendarContract
import androidx.core.content.ContextCompat
import org.classflow.data.model.CalendarMapping
import org.classflow.data.model.TimelineItem
import java.text.SimpleDateFormat
import java.util.*

/**
 * Android system calendar synchronization engine using CalendarContract.
 * Maps timetable occurrences to system events and manages duplicate prevention.
 */
class AndroidCalendarSyncService(private val context: Context) {
    companion object {
        const val CALENDAR_NAME = "ClassFlow 课程表"
        const val ACCOUNT_NAME = "ClassFlow"
        const val ACCOUNT_TYPE = CalendarContract.ACCOUNT_TYPE_LOCAL
    }

    data class SyncResult(
        val createdCount: Int,
        val updatedCount: Int,
        val deletedCount: Int,
        val newMappings: List<CalendarMapping>,
        val partialFailure: String? = null
    )

    fun hasCalendarPermission(): Boolean {
        val hasRead = ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.READ_CALENDAR
        ) == PackageManager.PERMISSION_GRANTED
        val hasWrite = ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.WRITE_CALENDAR
        ) == PackageManager.PERMISSION_GRANTED
        return hasRead && hasWrite
    }

    /**
     * Finds or creates a dedicated ClassFlow calendar in the Android CalendarProvider.
     */
    fun getOrCreateCalendarId(calendarName: String = CALENDAR_NAME): Long? {
        if (!hasCalendarPermission()) return null
        val effectiveName = calendarName.trim().ifEmpty { CALENDAR_NAME }

        val projection = arrayOf(CalendarContract.Calendars._ID, CalendarContract.Calendars.NAME)
        val uri = CalendarContract.Calendars.CONTENT_URI
        val selection = "${CalendarContract.Calendars.NAME} = ? AND " +
            "${CalendarContract.Calendars.ACCOUNT_NAME} = ? AND ${CalendarContract.Calendars.ACCOUNT_TYPE} = ?"
        val selectionArgs = arrayOf(effectiveName, ACCOUNT_NAME, ACCOUNT_TYPE)

        context.contentResolver.query(uri, projection, selection, selectionArgs, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                return cursor.getLong(0)
            }
        }

        // Create new local calendar
        val values = ContentValues().apply {
            put(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT_NAME)
            put(CalendarContract.Calendars.ACCOUNT_TYPE, ACCOUNT_TYPE)
            put(CalendarContract.Calendars.NAME, effectiveName)
            put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, effectiveName)
            put(CalendarContract.Calendars.CALENDAR_COLOR, 0xFF007AFF.toInt())
            put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.CAL_ACCESS_OWNER)
            put(CalendarContract.Calendars.OWNER_ACCOUNT, ACCOUNT_NAME)
            put(CalendarContract.Calendars.VISIBLE, 1)
            put(CalendarContract.Calendars.SYNC_EVENTS, 1)
        }

        val syncUri = uri.buildUpon()
            .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
            .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT_NAME)
            .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, ACCOUNT_TYPE)
            .build()

        val insertUri = context.contentResolver.insert(syncUri, values)
        return insertUri?.lastPathSegment?.toLongOrNull()
    }

    /**
     * Synchronizes a list of timetable occurrences to Android CalendarProvider.
     * Mappings are scoped per semester, keyed by stable entity IDs, diffed by content hash,
     * parsed in the semester time zone, and keep CalendarContract reminders in sync.
     */
    fun syncOccurrences(
        occurrences: List<TimelineItem>,
        semesterId: String,
        existingMappings: List<CalendarMapping>,
        reminderMinutes: Int = 15,
        calendarName: String = CALENDAR_NAME,
        includeNotes: Boolean = true,
        timeZoneId: String? = null
    ): SyncResult {
        val calendarId = getOrCreateCalendarId(calendarName) ?: return SyncResult(0, 0, 0, existingMappings)
        val zoneId = timeZoneId?.takeIf { it.isNotBlank() } ?: TimeZone.getDefault().id
        val effectiveMinutes = reminderMinutes.coerceAtLeast(0)

        val otherSemesterMappings = existingMappings.filter { it.semesterId != semesterId }
        val mappingMap = existingMappings.filter { it.semesterId == semesterId }.associateBy {
            CalendarSyncRules.mappingKey(it.semesterId, it.courseId, it.scheduleId, it.occurrenceDate, it.startSection, it.endSection)
        }.toMutableMap()

        val activeItems = CalendarSyncRules.occurrencesToSyncSpans(occurrences.filter {
            it.status != org.classflow.data.model.OccurrenceStatus.CANCELLED && it.isCurrentWeek
        })
        val resultMappings = otherSemesterMappings.toMutableList()
        var created = 0
        var updated = 0
        var deleted = 0
        val isoUtc = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }

        var partialFailure: String? = null
        for (span in activeItems) {
            var removedMapping: CalendarMapping? = null
            try {
                val item = span.item
                val mappingDate = span.mappingDate
                val startMillis = if (item.isAllDay) {
                    CalendarSyncRules.allDayStartMillis(mappingDate)
                } else {
                    CalendarSyncRules.eventEpochMillis(mappingDate, item.startTime.orEmpty(), zoneId)
                } ?: continue
                val endMillis = if (item.isAllDay) {
                    CalendarSyncRules.allDayStartMillis(span.endDateExclusive)
                } else {
                    CalendarSyncRules.eventEpochMillis(mappingDate, item.endTime.orEmpty(), zoneId)
                } ?: continue
                if (endMillis <= startMillis) continue
                val eventTimeZone = if (item.isAllDay) "UTC" else zoneId

                val key = CalendarSyncRules.mappingKey(
                    semesterId, item.courseId, item.scheduleId, mappingDate, item.startSection, item.endSection
                )
                val title = item.title
                val location = item.location.orEmpty()
                val description = if (includeNotes) {
                    "任课教师：${item.teacher ?: "暂无"}\n节次：第 ${item.startSection}-${item.endSection} 节" +
                        (item.notes?.takeIf { it.isNotBlank() }?.let { "\n$it" } ?: "")
                } else {
                    item.notes.orEmpty()
                }
                val hash = CalendarSyncRules.contentHash(
                    title, location, description, startMillis, endMillis, effectiveMinutes,
                    eventTimeZone, item.isAllDay, calendarId
                )
                val existing = mappingMap.remove(key)
                removedMapping = existing
                val existingEventId = existing?.externalEventId?.toLongOrNull()
                val existingCalendarId = existing?.let { mapping ->
                    mapping.calendarId ?: existingEventId?.let { queryEventCalendarId(it) }
                }
                var migratedFromAnotherCalendar = false
                if (existing != null && existingEventId != null &&
                    existingCalendarId != null && existingCalendarId != calendarId
                ) {
                    val oldUri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, existingEventId)
                    if (context.contentResolver.delete(oldUri, null, null) > 0) {
                        deleted++
                    }
                    migratedFromAnotherCalendar = true
                }

                val values = ContentValues().apply {
                    put(CalendarContract.Events.DTSTART, startMillis)
                    put(CalendarContract.Events.DTEND, endMillis)
                    put(CalendarContract.Events.TITLE, title)
                    put(CalendarContract.Events.EVENT_LOCATION, location)
                    put(CalendarContract.Events.DESCRIPTION, description)
                    put(CalendarContract.Events.CALENDAR_ID, calendarId)
                    put(CalendarContract.Events.EVENT_TIMEZONE, eventTimeZone)
                    put(CalendarContract.Events.ALL_DAY, if (item.isAllDay) 1 else 0)
                    put(CalendarContract.Events.HAS_ALARM, if (effectiveMinutes > 0) 1 else 0)
                }

                if (existing != null && existingEventId != null && !migratedFromAnotherCalendar) {
                    if (existing.contentHash == hash && existingCalendarId == calendarId) {
                        // The event or its reminder may have been deleted outside ClassFlow; verify
                        // existence before skipping, otherwise a missing event would never be rebuilt.
                        val eventStillExists = runCatching {
                            context.contentResolver.query(
                                ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, existingEventId),
                                arrayOf(CalendarContract.Events._ID),
                                null, null, null
                            )?.use { it.moveToFirst() } ?: false
                        }.getOrDefault(true)
                        if (eventStillExists) {
                            runCatching { updateReminder(existingEventId, effectiveMinutes) }
                            resultMappings.add(
                                existing.copy(calendarId = calendarId)
                            )
                            continue
                        }
                    }
                    val eventUri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, existingEventId)
                    val rows = context.contentResolver.update(eventUri, values, null, null)
                    if (rows <= 0) {
                        // Event disappeared from system calendar; recreate below.
                    } else {
                        updated++
                        resultMappings.add(
                            existing.copy(
                                contentHash = hash,
                                lastSyncedAt = isoUtc.format(Date()),
                                calendarId = calendarId
                            )
                        )
                        runCatching { updateReminder(existingEventId, effectiveMinutes) }
                        continue
                    }
                }

                val eventUri = context.contentResolver.insert(CalendarContract.Events.CONTENT_URI, values)
                val eventIdLong = eventUri?.lastPathSegment?.toLongOrNull() ?: continue
                created++
                resultMappings.add(
                    CalendarMapping(
                        semesterId = semesterId,
                        courseId = item.courseId.orEmpty(),
                        scheduleId = item.scheduleId.orEmpty(),
                        occurrenceDate = mappingDate,
                        startSection = item.startSection,
                        endSection = item.endSection,
                        externalEventId = eventIdLong.toString(),
                        contentHash = hash,
                        lastSyncedAt = isoUtc.format(Date()),
                        calendarId = calendarId
                    )
                )
                runCatching { updateReminder(eventIdLong, effectiveMinutes) }

            } catch (error: Exception) {
                removedMapping?.let { resultMappings.add(it) }
                partialFailure = error.message?.takeIf { it.isNotBlank() } ?: error.javaClass.simpleName
                break
            }
        }

        // Prune only mappings belonging to this semester when the main pass completed.
        if (partialFailure == null) {
            val iterator = mappingMap.entries.iterator()
            try {
                while (iterator.hasNext()) {
                    val mapping = iterator.next().value
                    val eventId = mapping.externalEventId.toLongOrNull()
                    if (eventId == null) {
                        iterator.remove()
                        continue
                    }
                    val eventUri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
                    deleted += context.contentResolver.delete(eventUri, null, null)
                    iterator.remove()
                }
            } catch (error: Exception) {
                partialFailure = error.message?.takeIf { it.isNotBlank() } ?: error.javaClass.simpleName
            }
        }
        // Keep unprocessed/remaining mappings so a later sync can resume without duplicating events.
        resultMappings.addAll(mappingMap.values)

        return SyncResult(created, updated, deleted, resultMappings, partialFailure)
    }

    private fun queryEventCalendarId(eventId: Long): Long? {
        val uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
        return runCatching {
            context.contentResolver.query(
                uri,
                arrayOf(CalendarContract.Events.CALENDAR_ID),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getLong(0) else null
            }
        }.getOrNull()
    }

    private fun updateReminder(eventId: Long, reminderMinutes: Int) {
        val selection = "${CalendarContract.Reminders.EVENT_ID} = ?"
        context.contentResolver.delete(CalendarContract.Reminders.CONTENT_URI, selection, arrayOf(eventId.toString()))
        if (reminderMinutes > 0) {
            val reminderValues = ContentValues().apply {
                put(CalendarContract.Reminders.EVENT_ID, eventId)
                put(CalendarContract.Reminders.MINUTES, reminderMinutes)
                put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
            }
            context.contentResolver.insert(CalendarContract.Reminders.CONTENT_URI, reminderValues)
        }
    }

    /** Removes previously synchronized system-calendar events. */
    fun deleteEvents(mappings: List<CalendarMapping>): Int {
        if (!hasCalendarPermission()) return 0
        var deleted = 0
        mappings.forEach { mapping ->
            val eventId = mapping.externalEventId.toLongOrNull() ?: return@forEach
            val eventUri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
            deleted += context.contentResolver.delete(eventUri, null, null)
        }
        return deleted
    }
}
