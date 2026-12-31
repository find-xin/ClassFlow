#!/usr/bin/env python3
"""Generate the Xiaomi Band QuickApp schedule-data.js from a ClassFlow database.json."""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DB = Path.home() / ".local/share/classflow/database.json"
DEFAULT_OUT = ROOT / "apps/band-xiaomi/src/common/schedule-data.js"


def clock(value):
    match = re.search(r"(\d{1,2}):(\d{2})", str(value or ""))
    return f"{int(match.group(1)):02d}:{match.group(2)}" if match else None


def expand_weeks(schedule, total_weeks):
    raw_pattern = schedule.get("weekPattern")
    start_week = schedule.get("startWeek")
    end_week = schedule.get("endWeek")
    custom_weeks = schedule.get("customWeeks") or []
    if isinstance(raw_pattern, dict):
        pattern_type = str(raw_pattern.get("type") or "all").strip().lower()
        if raw_pattern.get("startWeek") is not None:
            start_week = raw_pattern.get("startWeek")
        if raw_pattern.get("endWeek") is not None:
            end_week = raw_pattern.get("endWeek")
        if raw_pattern.get("customWeeks"):
            custom_weeks = raw_pattern.get("customWeeks")
    elif isinstance(raw_pattern, str):
        pattern_type = raw_pattern.strip().lower()
    else:
        pattern_type = "all"

    try:
        sw = max(1, min(total_weeks, int(start_week if start_week is not None else 1)))
    except (TypeError, ValueError):
        sw = 1
    try:
        ew = max(sw, min(total_weeks, int(end_week if end_week is not None else total_weeks)))
    except (TypeError, ValueError):
        ew = total_weeks

    if pattern_type == "all":
        return list(range(sw, ew + 1))
    if pattern_type in ("odd", "single"):
        return [w for w in range(sw, ew + 1) if w % 2 == 1]
    if pattern_type in ("even", "double"):
        return [w for w in range(sw, ew + 1) if w % 2 == 0]
    if pattern_type == "custom":
        parsed = []
        for w in custom_weeks:
            try:
                num = int(w)
            except (TypeError, ValueError):
                continue
            if 1 <= num <= total_weeks:
                parsed.append(num)
        return sorted(set(parsed)) if parsed else list(range(sw, ew + 1))
    return list(range(sw, ew + 1))


def build_payload(database):
    semesters = database.get("semesters") or []
    if not semesters:
        raise SystemExit("database has no semester")
    semester = next((s for s in semesters if s.get("isCurrent")), semesters[0])
    semester_id = semester.get("id")
    default_semester_id = semesters[0].get("id")
    is_default_semester = semester_id == default_semester_id
    total_weeks = max(1, min(60, int(semester.get("totalWeeks") or 25)))
    sections = sorted(
        [
            {"n": int(s["section"]), "s": s["startTime"], "e": s["endTime"]}
            for s in semester.get("sections", [])
        ],
        key=lambda item: item["n"],
    )
    section_by_number = {s["n"]: s for s in sections}

    def in_active_semester(item):
        item_sem = item.get("semesterId")
        if item_sem:
            return item_sem == semester_id
        return is_default_semester

    courses = []
    active_ids = set()
    for course in database.get("courses", []):
        if not in_active_semester(course):
            continue
        for schedule in course.get("schedules", []):
            weeks = expand_weeks(schedule, total_weeks)
            if not weeks:
                continue
            sched_id = str(schedule.get("id") or "")
            if sched_id:
                active_ids.add(sched_id.lower())
            slot = {
                "t": course.get("name") or "",
                "r": schedule.get("teacher") or course.get("teacher") or "",
                "l": schedule.get("classroom") or "",
                "c": course.get("color") or "#0A84FF",
                "d": int(schedule["dayOfWeek"]),
                "a": int(schedule["startSection"]),
                "b": int(schedule["endSection"]),
                "w": weeks,
            }
            if sched_id:
                slot["i"] = sched_id
            courses.append(slot)

    events = []
    for event in database.get("calendarEvents", []):
        if not in_active_semester(event):
            continue
        start_date = (event.get("startDate") or str(event.get("startTime") or "")[:10]).strip()
        if not start_date:
            continue
        if (event.get("timeMode") or "time") == "sections":
            start_sec = section_by_number.get(int(event.get("startSection") or 1))
            end_sec = section_by_number.get(int(event.get("endSection") or event.get("startSection") or 1))
            start_time = start_sec["s"] if start_sec else "08:00"
            end_time = end_sec["e"] if end_sec else "09:00"
        else:
            start_time = clock(event.get("startTime")) or "08:00"
            end_time = clock(event.get("endTime")) or "09:00"
        event_id = str(event.get("id") or "")
        if event_id:
            active_ids.add(event_id.lower())
        item = {
            "t": event.get("title") or "",
            "c": event.get("color") or event.get("colorHex") or "#FF5A5F",
            "s": start_time,
            "e": end_time,
            "f": event.get("frequency") or "none",
            "sd": start_date[:10],
        }
        if event_id:
            item["i"] = event_id
        if event.get("endDate"):
            item["ed"] = str(event["endDate"])[:10]
        days = [int(day) for day in (event.get("customDaysOfWeek") or [])]
        if days:
            item["d"] = days
        interval_weeks = event.get("intervalWeeks")
        if interval_weeks is not None:
            try:
                iw = int(interval_weeks)
                if iw > 1:
                    item["iw"] = iw
            except (TypeError, ValueError):
                pass
        cw_raw = event.get("customWeeks") or []
        cw = []
        for w in cw_raw:
            try:
                num = int(w)
                if 1 <= num <= total_weeks:
                    cw.append(num)
            except (TypeError, ValueError):
                continue
        if cw:
            item["cw"] = sorted(set(cw))
        repeat_type = event.get("endRepeatType") or "never"
        if repeat_type != "never":
            item["et"] = repeat_type
        if event.get("endRepeatUntil"):
            item["eu"] = str(event["endRepeatUntil"])[:10]
        if event.get("endRepeatCount"):
            item["ec"] = int(event["endRepeatCount"])
        excluded = list(event.get("excludedDates") or [])
        if excluded:
            item["ex"] = excluded
        if event.get("location"):
            item["l"] = event["location"]
        events.append(item)

    exceptions = []
    for ex in database.get("exceptions", []):
        sid = str(ex.get("scheduleId") or "")
        if not sid or (active_ids and sid.lower() not in active_ids):
            continue
        ty = str(ex.get("type") or ex.get("exceptionType") or "").strip().lower()
        if ty not in ("cancel", "reschedule", "room_change", "makeup"):
            continue
        entry = {
            "i": str(ex.get("id") or ""),
            "sid": sid,
            "od": str(ex.get("originalDate") or "")[:10],
            "ty": ty,
        }
        if ex.get("targetDate"):
            entry["td"] = str(ex["targetDate"])[:10]
        if ex.get("targetStartSection") is not None:
            entry["sa"] = int(ex["targetStartSection"])
        if ex.get("targetEndSection") is not None:
            entry["sb"] = int(ex["targetEndSection"])
        if ex.get("targetClassroom"):
            entry["tc"] = str(ex["targetClassroom"])
        if ex.get("reason"):
            entry["rs"] = str(ex["reason"])
        exceptions.append(entry)

    return {
        "semester": {
            "n": semester.get("name") or "",
            "sd": str(semester.get("startDate") or "")[:10],
            "tw": total_weeks,
        },
        "sections": sections,
        "courses": courses,
        "events": events,
        "exceptions": exceptions,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--database", type=Path, default=DEFAULT_DB)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args()
    payload = build_payload(json.loads(args.database.read_text(encoding="utf-8")))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(
        "export default " + json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(
        f"Wrote {args.out} ({len(payload['courses'])} course slots, "
        f"{len(payload['events'])} events, {len(payload['exceptions'])} exceptions)"
    )


if __name__ == "__main__":
    main()
