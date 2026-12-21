package org.classflow

import org.classflow.data.local.CourseDataManager
import org.classflow.data.model.SectionTime
import org.classflow.data.model.TimetableProfile
import org.junit.Assert.*
import org.junit.Test

class TimetableProfileTest {
    @Test fun defaultProfilesMatchSharedIds() {
        val standard = TimetableProfile.standardDefault()
        val early = TimetableProfile.earlyDefault()
        assertEquals("11111111-1111-4111-8111-111111111101", standard.id)
        assertEquals("11111111-1111-4111-8111-111111111102", early.id)
        assertEquals("默认", standard.name)
        assertEquals(13, standard.sections.size)
        assertEquals("08:30", standard.sections.first().startTime)
        assertEquals("08:00", early.sections.first().startTime)
        assertEquals(12, early.sections.size)
    }

    @Test fun profileJsonRoundTripPreservesSectionsAndFlags() {
        val profiles = listOf(
            TimetableProfile.standardDefault(),
            TimetableProfile(
                id = "22222222-2222-4222-8222-222222222222",
                name = "夏季作息",
                sections = listOf(
                    SectionTime(2, "09:20", "10:05"),
                    SectionTime(1, "08:30", "09:15")
                ),
                fixedDuration = false,
                sectionDurationMinutes = 50
            )
        )
        val json = CourseDataManager.serializeTimetableProfiles(profiles)
        val parsed = CourseDataManager.deserializeTimetableProfiles(json)
        assertEquals(2, parsed.size)
        assertEquals("22222222-2222-4222-8222-222222222222", parsed[1].id)
        assertEquals("夏季作息", parsed[1].name)
        assertFalse(parsed[1].fixedDuration)
        assertEquals(50, parsed[1].sectionDurationMinutes)
        assertEquals(listOf(1, 2), parsed[1].sections.map { it.section })
        assertEquals("default standard count", 13, parsed[0].sections.size)
        assertTrue(CourseDataManager.deserializeTimetableProfiles("not-json").isEmpty())
    }
}
