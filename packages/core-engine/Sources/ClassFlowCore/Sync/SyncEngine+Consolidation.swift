import Foundation

extension SyncEngine {
    // MARK: - Schedule & Course Consolidation

    public static func consolidateSchedules(_ schedules: [CourseSchedule]) -> [CourseSchedule] {
        if schedules.count <= 1 { return schedules }
        let grouped = Dictionary(grouping: schedules, by: { $0.dayOfWeek })
        var result: [CourseSchedule] = []

        for (_, dayScheds) in grouped {
            var pending = dayScheds.sorted(by: { $0.startSection < $1.startSection })
            var i = 0
            while i < pending.count {
                var current = pending[i]
                var mergedAny = false
                var j = i + 1
                while j < pending.count {
                    let candidate = pending[j]
                    if canMergeOverlappingSchedules(current, candidate) {
                        current = mergedOverlappingSchedule(keeping: current, with: candidate)
                        pending.remove(at: j)
                        pending[i] = current
                        mergedAny = true
                    } else {
                        j += 1
                    }
                }
                if !mergedAny {
                    result.append(current)
                    i += 1
                }
            }
        }
        return result.sorted(by: { $0.dayOfWeek == $1.dayOfWeek ? $0.startSection < $1.startSection : $0.dayOfWeek < $1.dayOfWeek })
    }

    public static func consolidateCourses(_ courses: [Course]) -> [Course] {
        if courses.count <= 1 {
            return courses.map {
                var c = $0
                c.schedules = consolidateSchedules(c.schedules)
                return c
            }
        }
        var grouped: [String: [Course]] = [:]
        for c in courses {
            let key = "\(c.semesterId.uuidString)___\(c.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
            grouped[key, default: []].append(c)
        }

        var result: [Course] = []
        for (_, group) in grouped {
            if group.count == 1 {
                var c = group[0]
                c.schedules = consolidateSchedules(c.schedules)
                result.append(c)
            } else {
                var first = group[0]
                let allSchedules = group.flatMap { $0.schedules }
                first.schedules = consolidateSchedules(allSchedules)
                if first.teacher == nil || first.teacher!.isEmpty {
                    first.teacher = group.first(where: { $0.teacher != nil && !$0.teacher!.isEmpty })?.teacher
                }
                if first.notes == nil || first.notes!.isEmpty {
                    first.notes = group.first(where: { $0.notes != nil && !$0.notes!.isEmpty })?.notes
                }
                result.append(first)
            }
        }
        return result
    }
}
