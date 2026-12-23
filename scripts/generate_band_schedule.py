#!/usr/bin/env python3
"""Generate the Xiaomi Band QuickApp schedule-data.js from a ClassFlow database.json."""
import argparse
import datetime
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DB = Path.home() / ".local/share/classflow/database.json"
DEFAULT_OUT = ROOT / "apps/band-xiaomi/src/common/schedule-data.js"


def clock(value):
    match = re.search(r"(\d{1,2}):(\d{2})", str(value or ""))
    return f"{int(match.group(1)):02d}:{match.group(2)}" if match else None


def build_payload(database):
    semesters = database.get("semesters") or []
    if not semesters:
        raise SystemExit("database has no semester")
    semester = next((s for s in semesters if s.get("isCurrent")), semesters[0])
    total_weeks = max(1, min(60, int(semester.get("totalWeeks") or 25)))
    sections = sorted(
        [
            {"n": int(s["section"]), "s": s["startTime"], "e": s["endTime"]}
            for s in semester.get("sections", [])
        ],
        key=lambda item: item["n"],
    )
    section_by_number = {s["n"]: s for s in sections}

    courses = []
    for course in database.get("courses", []):
        for schedule in course.get("schedules", []):
            pattern = schedule.get("weekPattern") or {}
            pattern_type = pattern.get("type", "all")
            if pattern_type == "all":
                weeks = list(range(1, total_weeks + 1))
            elif pattern_type == "double":
                weeks = [w for w in range(1, total_weeks + 1) if w % 2 == 0]
            else:
                weeks = [int(w) for w in (pattern.get("customWeeks") or [])]
            if not weeks:
                continue
            courses.append(
                {
                    "t": course.get("name") or "",
                    "r": schedule.get("teacher") or course.get("teacher") or "",
                    "l": schedule.get("classroom") or "",
                    "c": course.get("color") or "#0A84FF",
                    "d": int(schedule["dayOfWeek"]),
                    "a": int(schedule["startSection"]),
                    "b": int(schedule["endSection"]),
                    "w": weeks,
                }
            )

    events = []
    for event in database.get("calendarEvents", []):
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
        item = {
            "t": event.get("title") or "",
            "c": event.get("color") or event.get("colorHex") or "#FF5A5F",
            "s": start_time,
            "e": end_time,
            "f": event.get("frequency") or "none",
            "sd": start_date[:10],
        }
        if event.get("endDate"):
            item["ed"] = str(event["endDate"])[:10]
        days = [int(day) for day in (event.get("customDaysOfWeek") or [])]
        if days:
            item["d"] = days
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

    return {
        "semester": {
            "n": semester.get("name") or "",
            "sd": str(semester.get("startDate") or "")[:10],
            "tw": total_weeks,
        },
        "sections": sections,
        "courses": courses,
        "events": events,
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
    print(f"Wrote {args.out} ({len(payload['courses'])} course slots, {len(payload['events'])} events)")


if __name__ == "__main__":
    main()
