#include "core/engine/AgendaTimelinePolicy.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/engine/ConflictDetector.h"
#include "core/engine/MenuBarTimelinePolicy.h"
#include "core/engine/ScheduleMutationCoordinator.h"
#include "core/engine/TaskRecurrence.h"
#include "core/engine/TimelineEngine.h"
#include "core/engine/TimetableLayout.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <gtest/gtest.h>

namespace {

classflow::Semester makeSemester(const std::string& start = "2026-10-19", int totalWeeks = 16) {
    classflow::Semester s;
    s.id = classflow::generateUuid();
    s.name = "Test";
    s.startDate = start;
    s.endDate = "2027-02-07";
    s.totalWeeks = totalWeeks;
    s.isCurrent = true;
    s.timeZone = "Asia/Shanghai";
    s.sections = classflow::Semester::standardDefaultSections();
    return s;
}

classflow::CalendarEvent makeEvent(const std::string& freq, int count = 3) {
    classflow::CalendarEvent e;
    e.title = "Event";
    e.startTime = "2026-10-19T09:00:00";
    e.endTime = "2026-10-19T10:00:00";
    e.frequency = freq;
    e.startDate = "2026-10-19";
    e.endRepeatType = "count";
    e.endRepeatCount = count;
    return e;
}

} // namespace

TEST(M1WeekCalculatorTest, SlashDatesNormalizeAndInvalidDatesFallBackToToday) {
    classflow::WeekCalculator calc("Asia/Shanghai");
    EXPECT_EQ(calc.weekIndex("2026-09-07", " 2026/09/07 "), 1);
    EXPECT_EQ(calc.dateStringsInWeek(1, " 2026/09/07 ").front(), std::string("2026-09-07"));
    EXPECT_TRUE(calc.weekIndex("2099-01-05", "not-a-date").has_value());
    EXPECT_FALSE(calc.dateStringsInWeek(1, "not-a-date").empty());
    EXPECT_FALSE(calc.dateString(1, 1, "not-a-date").empty());
    EXPECT_NO_THROW((void)calc.dateForWeek(1, 1, "not-a-date"));
}

TEST(M1WeekCalculatorTest, CalculatesWeeksAndDatesAccurately) {
    classflow::WeekCalculator calc("Asia/Shanghai");
    EXPECT_EQ(calc.weekIndex("2026-09-07", "2026-09-07"), 1);
    EXPECT_EQ(calc.weekIndex("2026-09-14", "2026-09-07"), 2);
    EXPECT_EQ(calc.dateString(2, 3, "2026-09-07"), "2026-09-16");
    auto dates = calc.dateStringsInWeek(1, "2026-09-07");
    ASSERT_EQ(dates.size(), 7u);
    EXPECT_EQ(dates.front(), "2026-09-07");
    EXPECT_EQ(dates.back(), "2026-09-13");
}

TEST(M1RecurrenceTest, AllFrequenciesAndLegacyEmptyFiltersMatchSwift) {
    auto sem = makeSemester();
    classflow::CalendarEventProjector projector("Asia/Shanghai");

    std::vector<std::pair<std::string, std::vector<std::string>>> cases = {
        {"daily", {"2026-10-19", "2026-10-20", "2026-10-21"}},
        {"workdays", {"2026-10-19", "2026-10-20", "2026-10-21"}},
        {"weekends", {"2026-10-24", "2026-10-25", "2026-10-31"}},
        {"weekly", {"2026-10-19", "2026-10-26", "2026-11-02"}},
        {"biweekly", {"2026-10-19", "2026-11-02", "2026-11-16"}},
        {"monthly", {"2026-10-19", "2026-11-19", "2026-12-19"}},
    };
    for (const auto& [freq, expected] : cases) {
        EXPECT_EQ(projector.occurrenceDates(makeEvent(freq), sem, "2027-01-31"), expected) << freq;

        auto legacy = makeEvent(freq);
        legacy.customWeeks = std::set<int>{};
        legacy.customDaysOfWeek = std::set<int>{};
        EXPECT_EQ(projector.occurrenceDates(legacy, sem, "2027-01-31"), expected) << freq;
    }

    auto custom = makeEvent("customDays");
    custom.customDaysOfWeek = std::set<int>{2, 4};
    EXPECT_EQ(projector.occurrenceDates(custom, sem, "2027-01-31"),
              (std::vector<std::string>{"2026-10-20", "2026-10-22", "2026-10-27"}));

    custom.frequency = "customWeeks";
    custom.customWeeks = std::set<int>{1, 3};
    custom.customDaysOfWeek = std::set<int>{1};
    EXPECT_EQ(projector.occurrenceDates(custom, sem, "2027-01-31"),
              (std::vector<std::string>{"2026-10-19", "2026-11-02"}));
}

TEST(M1RecurrenceTest, WindowedProjectionSkipsAncientDaysButKeepsCountSemantics) {
    auto sem = makeSemester("2020-01-06", 400);
    classflow::CalendarEventProjector projector("Asia/Shanghai");

    // Long-running recurring event starting years before the projected week.
    classflow::CalendarEvent weekly;
    weekly.title = "Weekly";
    weekly.startDate = "2020-01-06";
    weekly.startTime = "2020-01-06T09:00:00";
    weekly.endTime = "2020-01-06T10:00:00";
    weekly.frequency = "weekly";
    weekly.endRepeatType = "never";

    const auto dates = classflow::WeekCalculator("Asia/Shanghai").dateStringsInWeek(363, sem.startDate);
    ASSERT_EQ(dates.front(), "2026-12-14");
    auto projected = projector.project(weekly, sem, 363);
    ASSERT_EQ(projected.size(), 1u);
    EXPECT_EQ(projected[0].date, "2026-12-14");

    // Multi-day series: an origin on Sunday before the week still projects
    // its tail into Monday, even though enumeration starts near the window.
    classflow::CalendarEvent overnight = weekly;
    overnight.frequency = "customDays";
    overnight.customDaysOfWeek = std::set<int>{1, 7};
    overnight.startDate = "2020-01-05";
    overnight.startTime = "2020-01-05T19:00:00";
    overnight.endTime = "2020-01-06T10:00:00";
    auto overnightItems = projector.project(overnight, sem, 363);
    ASSERT_EQ(overnightItems.size(), 4u);
    EXPECT_EQ(overnightItems[0].date, "2026-12-14");
    EXPECT_EQ(overnightItems[0].startTime, "00:00");
    EXPECT_EQ(overnightItems[0].recurrenceOriginDate, "2026-12-13");
    EXPECT_EQ(overnightItems[1].date, "2026-12-14");
    EXPECT_EQ(overnightItems[1].startTime, "19:00");
    EXPECT_EQ(overnightItems[2].date, "2026-12-15");
    EXPECT_EQ(overnightItems[2].endTime, "10:00");
    EXPECT_EQ(overnightItems[3].date, "2026-12-20");
    EXPECT_EQ(overnightItems[3].startTime, "19:00");

    // A count-limited series that ended years ago must not reappear.
    classflow::CalendarEvent oldCount = weekly;
    oldCount.frequency = "daily";
    oldCount.endRepeatType = "count";
    oldCount.endRepeatCount = 3;
    EXPECT_TRUE(projector.project(oldCount, sem, 363).empty());
}

TEST(M1RecurrenceTest, ExclusionsPreserveOriginDateAndDoNotExtendCount) {
    auto sem = makeSemester();
    classflow::CalendarEventProjector projector("Asia/Shanghai");

    auto trip = makeEvent("daily", 3);
    trip.startTime = "2026-10-19T19:00:00";
    trip.endTime = "2026-10-20T10:00:00";
    trip.excludedDates = {"2026-10-20"};

    auto items = projector.project(trip, sem, 1);
    // 2026-10-19 (19:00-23:59) + 2026-10-20 (00:00-10:00 from origin 2026-10-19)
    // + 2026-10-21 (19:00-23:59) + 2026-10-22 (00:00-10:00 from origin 2026-10-21)
    ASSERT_EQ(items.size(), 4u);
    EXPECT_EQ(items[0].date, "2026-10-19");
    EXPECT_EQ(items[0].recurrenceOriginDate, "2026-10-19");
    EXPECT_EQ(items[1].date, "2026-10-20");
    EXPECT_EQ(items[1].recurrenceOriginDate, "2026-10-19");
    EXPECT_EQ(items[2].date, "2026-10-21");
    EXPECT_EQ(items[2].recurrenceOriginDate, "2026-10-21");
    EXPECT_EQ(items[3].date, "2026-10-22");
    EXPECT_EQ(items[3].recurrenceOriginDate, "2026-10-21");
}

TEST(M1LayoutPolicyTest, CourseSuppressesOverlappingEventAndRestoresWhenCancelledOrNonCurrent) {
    auto sem = makeSemester("2026-10-19", 16);

    classflow::Course course;
    course.semesterId = sem.id;
    course.name = "高等数学";
    classflow::CourseSchedule sched;
    sched.courseId = course.id;
    sched.dayOfWeek = 1;
    sched.startSection = 1; // 08:00-09:35
    sched.endSection = 2;
    sched.weekPattern = classflow::WeekPattern::odd();
    course.schedules = {sched};

    classflow::CalendarEvent ev;
    ev.semesterId = sem.id;
    ev.title = "科研例会";
    ev.startTime = "2026-10-19T08:30:00";
    ev.endTime = "2026-10-19T09:15:00";
    ev.frequency = "weekly";
    ev.startDate = "2026-10-19";

    classflow::TimelineEngine engine("Asia/Shanghai");
    classflow::CalendarEventProjector projector("Asia/Shanghai");

    // Case 1: Week 1 (odd week -> active course present) -> event hidden
    auto w1Items = engine.generateOccurrences(sem, {course}, {}, 1, 1, true);
    auto w1Events = projector.project(ev, sem, 1);
    w1Items.insert(w1Items.end(), w1Events.begin(), w1Events.end());
    auto layout1 = classflow::TimetableLayout::computeDayLayout(w1Items, sem.sections, 150.0, 64.0);
    ASSERT_EQ(layout1.size(), 1u);
    EXPECT_EQ(layout1[0].item.sourceType, classflow::TimelineItem::SourceType::Course);

    // Case 2: Week 1 with course cancelled -> event automatically reappears
    classflow::ScheduleException cancelEx;
    cancelEx.scheduleId = sched.id;
    cancelEx.originalDate = "2026-10-19";
    cancelEx.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;
    auto w1Cancelled = engine.generateOccurrences(sem, {course}, {cancelEx}, 1, 1, true);
    w1Cancelled.insert(w1Cancelled.end(), w1Events.begin(), w1Events.end());
    auto layoutCancelled = classflow::TimetableLayout::computeDayLayout(w1Cancelled, sem.sections, 150.0, 64.0);
    bool foundEvent = false;
    for (const auto& card : layoutCancelled) {
        if (card.item.sourceType == classflow::TimelineItem::SourceType::CalendarEvent) foundEvent = true;
    }
    EXPECT_TRUE(foundEvent);

    // Case 3: Week 2 (even week -> non-current-week course) -> event appears (takes precedence over non-current course)
    auto w2Items = engine.generateOccurrences(sem, {course}, {}, 2, 2, true);
    auto w2Events = projector.project(ev, sem, 2);
    w2Items.insert(w2Items.end(), w2Events.begin(), w2Events.end());
    auto layout2 = classflow::TimetableLayout::computeDayLayout(w2Items, sem.sections, 150.0, 64.0);
    ASSERT_EQ(layout2.size(), 1u);
    EXPECT_EQ(layout2[0].item.sourceType, classflow::TimelineItem::SourceType::CalendarEvent);

    // Also verify MenuBarTimelinePolicy hides overlapping event during active course
    auto mondayMorning = classflow::localDateTimeToTimePoint("2026-10-19", 8 * 60 + 15, "Asia/Shanghai");
    auto mbSnap = classflow::MenuBarTimelinePolicy::build(sem, {course}, {ev}, {}, {sem}, mondayMorning);
    ASSERT_TRUE(mbSnap.ongoing.has_value());
    EXPECT_EQ(mbSnap.ongoing->item.title, "高等数学");
    EXPECT_TRUE(mbSnap.concurrentOngoing.empty());
    EXPECT_FALSE(mbSnap.next.has_value());
}

TEST(M1LayoutPolicyTest, CompanionDayTemplateMatchesFullBuildAcrossMinuteTicks) {
    auto sem = makeSemester("2026-10-19", 16);

    classflow::Course course;
    course.semesterId = sem.id;
    course.name = "高等数学";
    classflow::CourseSchedule sched;
    sched.courseId = course.id;
    sched.dayOfWeek = 1;
    sched.startSection = 1;
    sched.endSection = 2;
    sched.weekPattern = classflow::WeekPattern::all();
    course.schedules = {sched};

    classflow::CalendarEvent freeEvent;
    freeEvent.semesterId = sem.id;
    freeEvent.title = "午间讨论";
    freeEvent.startTime = "2026-10-19T11:00:00";
    freeEvent.endTime = "2026-10-19T12:00:00";
    freeEvent.startDate = "2026-10-19";
    freeEvent.frequency = "none";

    classflow::CalendarEvent overlappingEvent = freeEvent;
    overlappingEvent.id = classflow::generateUuid();
    overlappingEvent.title = "冲突日程";
    overlappingEvent.startTime = "2026-10-19T08:30:00";
    overlappingEvent.endTime = "2026-10-19T09:00:00";

    const auto templateTime = classflow::localDateTimeToTimePoint("2026-10-19", 8 * 60, "Asia/Shanghai");
    auto dayTemplate = classflow::MenuBarTimelinePolicy::buildDayTemplate(
        sem, {course}, {freeEvent, overlappingEvent}, {}, {sem}, templateTime);
    EXPECT_EQ(dayTemplate.currentWeek, 1);
    ASSERT_EQ(dayTemplate.entries.size(), 2u);

    for (int minutes : {8 * 60 + 15, 8 * 60 + 45, 9 * 60 + 35, 11 * 60 + 30}) {
        const auto now = classflow::localDateTimeToTimePoint("2026-10-19", minutes, "Asia/Shanghai");
        const auto full = classflow::MenuBarTimelinePolicy::build(
            sem, {course}, {freeEvent, overlappingEvent}, {}, {sem}, now);
        const auto cached = classflow::MenuBarTimelinePolicy::snapshotFromTemplate(dayTemplate, minutes);
        EXPECT_EQ(cached, full) << "minutes=" << minutes;
    }
}

TEST(M1LayoutPolicyTest, ExpandsSectionsAndKeepsTouchingItemsFullWidth) {
    auto sem = makeSemester("2026-10-19", 16);

    classflow::TimelineItem early;
    early.title = "早读";
    early.dayOfWeek = 1;
    early.startSection = 1;
    early.endSection = 1;
    early.startTime = "07:30";
    early.endTime = "08:00";
    early.isCurrentWeek = true;

    classflow::TimelineItem late;
    late.title = "晚自习";
    late.dayOfWeek = 1;
    late.startSection = 16;
    late.endSection = 16;
    late.startTime = "23:00";
    late.endTime = "23:45";
    late.isCurrentWeek = true;

    auto expanded = classflow::TimetableLayout::expandSections(sem.sections, {early, late});
    ASSERT_GE(expanded.size(), sem.sections.size() + 2);
    EXPECT_EQ(expanded.front().section, 0);
    EXPECT_EQ(expanded.front().startTime, "07:30");
    EXPECT_EQ(expanded.front().endTime, "08:00");
    EXPECT_EQ(expanded.back().section, 99);
    EXPECT_EQ(expanded.back().endTime, "23:45");
    bool has16 = false;
    for (const auto& s : expanded) {
        if (s.section == 16) has16 = true;
    }
    EXPECT_TRUE(has16);

    classflow::TimelineItem dinner;
    dinner.title = "晚餐";
    dinner.startTime = "17:30";
    dinner.endTime = "18:00";
    dinner.isCurrentWeek = true;
    classflow::TimelineItem english;
    english.title = "英语";
    english.startTime = "18:00";
    english.endTime = "19:00";
    english.isCurrentWeek = true;

    auto cards = classflow::TimetableLayout::computeDayLayout({dinner, english}, sem.sections, 150.0, 64.0);
    ASSERT_EQ(cards.size(), 2u);
    for (const auto& card : cards) {
        EXPECT_DOUBLE_EQ(card.cardWidth, 150.0);
        EXPECT_DOUBLE_EQ(card.xOffset, 0.0);
    }
}

TEST(M1MutationAndTaskTest, ScheduleMutationAndTaskRecurrenceWorkDeterministically) {
    auto sem = makeSemester("2026-09-07", 20);
    classflow::Course c;
    c.semesterId = sem.id;
    c.name = "Phys";
    classflow::CourseSchedule s;
    s.courseId = c.id;
    s.dayOfWeek = 1;
    s.startSection = 1;
    s.endSection = 2;
    s.classroom = "A101";
    s.weekPattern = classflow::WeekPattern::range(1, 16);
    c.schedules = {s};

    classflow::ScheduleMutationCoordinator coord;
    auto splitRes = coord.applyScheduleMutation(c, s.id, classflow::EditingScope::ThisAndFuture,
                                                5, 20, "2026-10-05", 3, 3, 4, "B202");
    ASSERT_EQ(splitRes.updatedCourse.schedules.size(), 2u);
    EXPECT_TRUE(splitRes.updatedCourse.schedules[0].weekPattern.isActive(4, 20));
    EXPECT_FALSE(splitRes.updatedCourse.schedules[0].weekPattern.isActive(5, 20));
    EXPECT_TRUE(splitRes.updatedCourse.schedules[1].weekPattern.isActive(5, 20));
    EXPECT_EQ(splitRes.updatedCourse.schedules[1].classroom, "B202");

    classflow::PomodoroTask task;
    task.title = "Review";
    task.targetMinutes = 45;
    task.startDate = "2026-10-19";
    task.dueDate = "2026-10-19 18:00";
    task.frequency = "daily";
    task.endRepeatType = "count";
    task.endRepeatCount = 2;

    auto next1 = classflow::TaskRecurrence::next(task, sem, "Asia/Shanghai");
    ASSERT_TRUE(next1.has_value());
    EXPECT_EQ(next1->startDate, "2026-10-20");
    EXPECT_EQ(next1->dueDate, "2026-10-20 18:00");
    EXPECT_EQ(next1->targetMinutes, 45);
    auto next2 = classflow::TaskRecurrence::next(task, sem, "Asia/Shanghai");
    ASSERT_TRUE(next2.has_value());
    EXPECT_EQ(next1->id, next2->id);
    EXPECT_FALSE(classflow::TaskRecurrence::next(*next1, sem, "Asia/Shanghai").has_value());
}

TEST(M1TimetableLayoutTest, SelectedCalendarEventSurvivesCourseOverlapSuppression) {
    classflow::TimelineItem course;
    course.id = "course-occ";
    course.sourceType = classflow::TimelineItem::SourceType::Course;
    course.title = "Course";
    course.date = "2026-09-07";
    course.startSection = 1;
    course.endSection = 2;
    course.startTime = "08:30";
    course.endTime = "09:15";
    course.isCurrentWeek = true;

    classflow::TimelineItem event = course;
    event.id = "event-occ";
    event.calendarEventId = "event-1";
    event.sourceType = classflow::TimelineItem::SourceType::CalendarEvent;
    event.title = "Event";

    const auto sections = classflow::Semester::standardDefaultSections();
    auto withoutSelection = classflow::TimetableLayout::computeDayLayout(
        {course, event}, sections, 120.0, 64.0, 4.0);
    EXPECT_EQ(withoutSelection.size(), 1u);

    auto withSelection = classflow::TimetableLayout::computeDayLayout(
        {course, event}, sections, 120.0, 64.0, 4.0, "event-occ");
    ASSERT_EQ(withSelection.size(), 2u);
    bool foundEvent = false;
    for (const auto& card : withSelection) {
        if (card.item.id == "event-occ") foundEvent = true;
    }
    EXPECT_TRUE(foundEvent);
}

TEST(M1MutationAndTaskTest, TaskRecurrenceNormalizesAliasesAndStopsAtUntilDate) {
    auto sem = makeSemester("2026-10-19", 16);

    classflow::PomodoroTask nonRepeating;
    nonRepeating.title = "一次性任务";
    nonRepeating.dueDate = "2026-10-19 18:00";
    nonRepeating.frequency = "不重复";
    EXPECT_FALSE(classflow::TaskRecurrence::next(nonRepeating, sem, "Asia/Shanghai").has_value());

    classflow::PomodoroTask workday;
    workday.title = "工作日任务";
    workday.startDate = "2026-10-23"; // Friday
    workday.dueDate = "2026-10-23 18:00";
    workday.frequency = "workday";
    workday.endRepeatType = "until_date";
    workday.endRepeatUntil = "2026-10-27";
    auto next = classflow::TaskRecurrence::next(workday, sem, "Asia/Shanghai");
    ASSERT_TRUE(next.has_value());
    EXPECT_EQ(next->startDate, "2026-10-26"); // Monday
    EXPECT_TRUE(next->dueDate.has_value() && next->dueDate->rfind("2026-10-26", 0) == 0);

    classflow::PomodoroTask afterMonday = workday;
    afterMonday.startDate = "2026-10-26";
    auto tuesday = classflow::TaskRecurrence::next(afterMonday, sem, "Asia/Shanghai");
    ASSERT_TRUE(tuesday.has_value());
    EXPECT_EQ(tuesday->startDate, "2026-10-27");
    classflow::PomodoroTask afterTuesday = workday;
    afterTuesday.startDate = "2026-10-27";
    EXPECT_FALSE(classflow::TaskRecurrence::next(afterTuesday, sem, "Asia/Shanghai").has_value());
}

TEST(M1MutationAndTaskTest, ScheduleMutationSkipsEmptyFutureSchedule) {
    auto sem = makeSemester("2026-09-07", 6);
    classflow::Course course;
    course.semesterId = sem.id;
    course.name = "单周实验";
    classflow::CourseSchedule sched;
    sched.courseId = course.id;
    sched.dayOfWeek = 1;
    sched.startSection = 1;
    sched.endSection = 2;
    sched.weekPattern = classflow::WeekPattern::custom({1, 3, 5});
    course.schedules = {sched};

    classflow::ScheduleMutationCoordinator coordinator;
    auto result = coordinator.applyScheduleMutation(
        course, sched.id, classflow::EditingScope::ThisAndFuture, 6, 6,
        "2026-10-19", 2, 3, 4, "B101");
    ASSERT_EQ(result.updatedCourse.schedules.size(), 1u);
    ASSERT_TRUE(result.updatedCourse.schedules[0].weekPattern.customWeeks.has_value());
    EXPECT_EQ(*result.updatedCourse.schedules[0].weekPattern.customWeeks,
              (std::vector<int>{1, 3, 5}));
}

TEST(M1MutationAndTaskTest, TaskRecurrenceTrimsAndParsesDatetimePrefixes) {
    auto sem = makeSemester("2026-10-19", 16);
    classflow::PomodoroTask task;
    task.title = "前缀日期任务";
    task.startDate = "   ";
    task.dueDate = "  2026-10-19T18:30:00  ";
    task.frequency = "daily";

    auto next = classflow::TaskRecurrence::next(task, sem, "Asia/Shanghai");
    ASSERT_TRUE(next.has_value());
    EXPECT_EQ(next->startDate, "2026-10-20");
    ASSERT_TRUE(next->dueDate.has_value());
    EXPECT_EQ(*next->dueDate, "2026-10-20T18:30:00");
}
