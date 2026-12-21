import QtQuick
import QtQuick.Window
import "../../packaging/plasmoids/org.classflow.ClassFlow/contents/ui"

Window {
    id: win
    width: 648; height: 308; visible: true
    property var sample: ({
        date: "2026-12-14", week: 16, nowMinutes: 9 * 60 + 51,
        semester: "大四上学期",
        weekDisplayMode: "focusedGrid", weekTimeRangeMode: "auto",
        extraLargeDisplayMode: "coursesOnly", extraLargeTimeRangeMode: "fullDay",
        headerColor: "#1F1F1F", cardOpacity: 0.88, cardCornerRadius: 6,
        completedCount: 0, laterCount: 0,
        today: [{ id: "mon", title: "周一课", startTime: "09:00", endTime: "11:00", isOngoing: true, startsInMinutes: -1, remainingMinutes: 69, color: "#E37B75", isEvent: false }],
        ongoing: { id: "mon", title: "周一课", startTime: "09:00", endTime: "11:00", isOngoing: true, startsInMinutes: 0, remainingMinutes: 69, color: "#E37B75", isEvent: false },
        next: null, later: [], completed: [], allDay: [],
        weekSchedule: [
            { date: "2026-12-14", dayName: "周一", dayOfWeek: 1, courses: [{ id: "mon", title: "周一课", startTime: "09:00", endTime: "11:00", color: "#E37B75", isEvent: false }] },
            { date: "2026-12-15", dayName: "周二", dayOfWeek: 2, courses: [{ id: "tue", title: "周二课", startTime: "09:00", endTime: "10:00", color: "#E37B75", isEvent: false }] }
        ],
        nextWeekNumber: 17,
        nextWeekSchedule: [
            { date: "2026-12-21", dayName: "周一", dayOfWeek: 1, courses: [{ id: "nextmon", title: "下周一课", startTime: "09:00", endTime: "11:00", color: "#56A3A6", isEvent: false }] }
        ]
    })
    WidgetCard {
        id: card
        anchors.fill: parent
        widgetData: win.sample
        referenceDate: new Date(2026, 11, 14, 9, 51)
    }
    function check(cond, msg) {
        if (!cond) { console.log("ROLLOVER_TEST_FAIL: " + msg); return false }
        return true
    }
    Component.onCompleted: {
        var ok = true
        ok = check(card.effectiveData.date === "2026-12-14", "initial date") && ok
        ok = check(card.effectiveData.today.length === 1 && card.effectiveData.today[0].id === "mon", "initial today") && ok
        ok = check(!!card.effectiveData.ongoing && card.effectiveData.ongoing.remainingMinutes === 69,
                   "initial ongoing remaining") && ok

        // Large and ExtraLarge display settings resolve independently; an
        // older payload without XL keys inherits the Large settings.
        ok = check(card.resolvedDisplayMode(true) === "coursesOnly"
                   && card.resolvedTimeRangeMode(true) === "fullDay", "XL independent display settings") && ok
        ok = check(card.resolvedDisplayMode(false) === "focusedGrid"
                   && card.resolvedTimeRangeMode(false) === "auto", "Large display settings") && ok
        var legacy = {}
        for (var key in win.sample) {
            if (key !== "extraLargeDisplayMode" && key !== "extraLargeTimeRangeMode")
                legacy[key] = win.sample[key]
        }
        card.widgetData = legacy
        ok = check(card.resolvedDisplayMode(true) === "focusedGrid"
                   && card.resolvedTimeRangeMode(true) === "auto", "legacy payload inherits Large settings") && ok
        card.widgetData = win.sample

        // Same calendar day: a local minute tick refreshes countdowns and
        // transitions from the bundled day schedule without new payload data.
        card.referenceDate = new Date(2026, 11, 14, 10, 30)
        ok = check(!!card.effectiveData.ongoing && card.effectiveData.ongoing.id === "mon"
                   && card.effectiveData.ongoing.remainingMinutes === 30, "same-day ongoing remaining") && ok
        ok = check(card.effectiveData.today[0].isOngoing === true
                   && card.effectiveData.today[0].startsInMinutes === -1, "same-day today fields") && ok
        card.referenceDate = new Date(2026, 11, 14, 11, 30)
        ok = check(card.effectiveData.ongoing === null, "same-day ended ongoing cleared") && ok
        ok = check(card.effectiveData.completedCount === 1 && card.effectiveData.completed.length === 1
                   && card.effectiveData.completed[0].id === "mon", "same-day completed count") && ok
        ok = check(card.effectiveData.today.length === 1 && card.effectiveData.today[0].isOngoing === false,
                   "same-day ended today item") && ok
        ok = check(card.activeToday.length === 0 && card.prioritizedToday(3).length === 0
                   && card.remainingToday(3) === 0, "finished day clears active list") && ok

        // Same week: Monday -> Tuesday promotes that day from weekSchedule.
        card.referenceDate = new Date(2026, 11, 15, 0, 1)
        ok = check(card.effectiveData.date === "2026-12-15", "midweek rollover date") && ok
        ok = check(Number(card.effectiveData.week) === 16, "midweek rollover week") && ok
        ok = check(card.effectiveData.today.length === 1 && card.effectiveData.today[0].id === "tue", "midweek rollover today") && ok
        ok = check(card.effectiveData.ongoing === null, "midweek no ongoing") && ok
        ok = check(!!card.effectiveData.next && card.effectiveData.next.id === "tue"
                   && card.effectiveData.next.startsInMinutes === 539, "midweek next") && ok

        // Sunday -> Monday: promotes nextWeekSchedule + nextWeekNumber.
        card.referenceDate = new Date(2026, 11, 21, 9, 30)
        ok = check(card.effectiveData.date === "2026-12-21", "week rollover date") && ok
        ok = check(Number(card.effectiveData.week) === 17, "week rollover week") && ok
        ok = check(!!card.effectiveData.weekSchedule[0]
                   && card.effectiveData.weekSchedule[0].date === "2026-12-21", "week rollover schedule") && ok
        ok = check(card.effectiveData.nextWeekSchedule === null
                   && card.effectiveData.nextWeekNumber === null, "week rollover cleared nextWeek") && ok
        ok = check(card.effectiveData.today.length === 1 && card.effectiveData.today[0].id === "nextmon", "week rollover today") && ok
        ok = check(!!card.effectiveData.ongoing && card.effectiveData.ongoing.id === "nextmon", "week rollover ongoing") && ok

        // Offline snapshot older than the bundled 14-day window clears stale classes.
        card.referenceDate = new Date(2027, 1, 10, 9, 0)
        ok = check(card.effectiveData.date === "2027-02-10", "stale date") && ok
        ok = check(card.effectiveData.today.length === 0 && card.effectiveData.ongoing === null
                   && card.effectiveData.next === null, "stale cleared") && ok
        ok = check(card.effectiveData.weekSchedule.length === 0
                   && card.effectiveData.nextWeekSchedule === null
                   && card.effectiveData.nextWeekNumber === null, "stale timetable cleared") && ok

        if (!ok) {
            Qt.exit(1)
            return
        }
        // Layout geometry settles after polish; verify the XL slot actually
        // resolves to the independent ExtraLarge settings once laid out.
        layoutCheckTimer.start()
    }

    Timer {
        id: layoutCheckTimer
        interval: 50
        repeat: false
        onTriggered: {
            var ok = check(card.layoutMode === "xl" && card.displayMode === "coursesOnly"
                           && card.timeRangeMode === "fullDay", "XL layout resolves independent settings")
            if (ok) console.log("ROLLOVER_TEST_PASS")
            Qt.exit(ok ? 0 : 1)
        }
    }
}
