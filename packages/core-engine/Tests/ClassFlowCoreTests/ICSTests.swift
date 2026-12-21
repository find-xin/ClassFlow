import Foundation
import Testing
@testable import ClassFlowCore

@Suite("ICSTests")
struct ICSTests {
    let exporter = ICSExporter(timeZoneId: "Asia/Shanghai")
    let importer = ICSImporter(timeZoneId: "Asia/Shanghai")

    func makeTestSemesterAndCourse() -> (Semester, Course) {
        let semesterId = UUID()
        let semester = Semester(
            id: semesterId,
            name: "2026-2027 秋季学期",
            startDate: "2026-09-07",
            endDate: "2027-01-24",
            totalWeeks: 10,
            isCurrent: true,
            sections: [
                SectionTime(section: 1, startTime: "08:00", endTime: "08:45"),
                SectionTime(section: 2, startTime: "08:50", endTime: "09:35")
            ]
        )

        let courseId = UUID()
        let schedule = CourseSchedule(
            id: UUID(),
            courseId: courseId,
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            classroom: "东九楼 D102",
            weekPattern: .all
        )
        let course = Course(
            id: courseId,
            semesterId: semesterId,
            name: "高等数学",
            teacher: "张楚楚",
            color: "#4F46E5",
            notes: "期末闭卷",
            schedules: [schedule]
        )

        return (semester, course)
    }

    @Test("Export course occurrences to compliant RFC 5545 iCalendar string")
    func testExportToICS() throws {
        let (semester, course) = makeTestSemesterAndCourse()

        let icsContent = try exporter.exportToICS(
            semester: semester,
            courses: [course],
            exceptions: []
        )

        #expect(icsContent.contains("BEGIN:VCALENDAR"))
        #expect(icsContent.contains("VERSION:2.0"))
        #expect(icsContent.contains("SUMMARY:高等数学"))
        #expect(icsContent.contains("LOCATION:东九楼 D102"))
        #expect(icsContent.contains("DTSTART;TZID=Asia/Shanghai:20260907T080000"))
        #expect(icsContent.contains("DTEND;TZID=Asia/Shanghai:20260907T093500"))
        #expect(icsContent.contains("END:VCALENDAR"))
    }

    @Test("Parse RFC 5545 iCalendar string and convert to Course candidates")
    func testImportICS() throws {
        let (semester, course) = makeTestSemesterAndCourse()

        let icsContent = try exporter.exportToICS(
            semester: semester,
            courses: [course],
            exceptions: []
        )

        let parsedEvents = importer.parseICS(content: icsContent)
        #expect(!parsedEvents.isEmpty)
        #expect(parsedEvents[0].summary == "高等数学")
        #expect(parsedEvents[0].startTime == "08:00")
        #expect(parsedEvents[0].endTime == "09:35")

        let candidateCourses = importer.convertToCourses(
            events: parsedEvents,
            semester: semester
        )

        #expect(candidateCourses.count == 1)
        let importedCourse = candidateCourses[0]
        #expect(importedCourse.name == "高等数学")
        #expect(importedCourse.schedules.count == 1)
        #expect(importedCourse.schedules[0].dayOfWeek == 1)
        #expect(importedCourse.schedules[0].startSection == 1)
        #expect(importedCourse.schedules[0].endSection == 2)
        #expect(importedCourse.schedules[0].classroom == "东九楼 D102")
    }

    @Test("Import converts UTC and TZID timestamps into the target timezone and ignores VALARM descriptions")
    func testImportTimezoneConversionAndValarmIsolation() throws {
        let content = """
        BEGIN:VCALENDAR
        VERSION:2.0
        BEGIN:VEVENT
        UID:utc-event
        SUMMARY:UTC 跨日课程
        DTSTART:20261018T200000Z
        DTEND:20261018T210000Z
        DESCRIPTION:教师: 张老师
        BEGIN:VALARM
        ACTION:DISPLAY
        DESCRIPTION:提醒: UTC 跨日课程
        TRIGGER:-PT15M
        END:VALARM
        END:VEVENT
        BEGIN:VEVENT
        UID:ny-event
        SUMMARY:纽约上午课程
        DTSTART;TZID=America/New_York:20261019T080000
        DTEND;TZID=America/New_York:20261019T093000
        END:VEVENT
        END:VCALENDAR
        """
        let events = importer.parseICS(content: content)
        #expect(events.count == 2)
        let utc = try #require(events.first(where: { $0.uid == "utc-event" }))
        #expect(utc.dateString == "2026-10-19")
        #expect(utc.startTime == "04:00")
        #expect(utc.endTime == "05:00")
        #expect(utc.dayOfWeek == 1)
        #expect(utc.description == "教师: 张老师")
        #expect(utc.description?.contains("提醒:") == false)

        let ny = try #require(events.first(where: { $0.uid == "ny-event" }))
        #expect(ny.dateString == "2026-10-19")
        #expect(ny.startTime == "20:00")
        #expect(ny.endTime == "21:30")
    }

    @Test("Native ICS round trip preserves VEVENT description instead of overwriting it with VALARM text")
    func testValarmDoesNotCorruptDescriptionOnRoundTrip() throws {
        let (semester, course) = makeTestSemesterAndCourse()
        let content = try exporter.exportToICS(semester: semester, courses: [course], exceptions: [])
        let parsed = importer.parseICS(content: content)
        let first = try #require(parsed.first)
        #expect(first.description?.contains("教师: 张楚楚") == true)
        #expect(first.description?.contains("备注: 期末闭卷") == true)
        #expect(first.description?.hasPrefix("提醒:") == false)
        let converted = importer.convertToCourses(events: parsed, semester: semester)
        #expect(converted.first?.teacher == "张楚楚")
    }
}
