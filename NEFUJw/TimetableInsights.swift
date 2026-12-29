import Foundation
import SwiftUI

enum TimetableDisplayMode: String, CaseIterable, Identifiable, Hashable {
    case week
    case month
    case year
    case progress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "周"
        case .month: return "月"
        case .year: return "年"
        case .progress: return "进度"
        }
    }
}

enum TimetableProgressLevelKind: String, CaseIterable, Identifiable, Hashable {
    case day
    case week
    case month
    case semester

    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return "本日"
        case .week: return "本周"
        case .month: return "本月"
        case .semester: return "本学期"
        }
    }
}

struct TimetableSession: Identifiable, Hashable {
    let id: String
    let course: Course
    let date: Date
    let startSection: Int
    let endSection: Int

    var periodCount: Int {
        max(1, endSection - startSection + 1)
    }

    var periodLabel: String {
        if startSection == endSection {
            return "第\(startSection)节"
        }
        return "第\(startSection)-\(endSection)节"
    }

    /// 已完成的课节数：按每个小节结束时间逐节判断，正在上的课不会提前算完成。
    func completedPeriods(asOf now: Date) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let sessionDay = calendar.startOfDay(for: date)
        if sessionDay > today { return 0 }
        if sessionDay < today { return periodCount }
        var completed = 0
        for section in startSection...endSection {
            if let end = TimetableTimeSlot.endDate(on: date, section: section), now >= end {
                completed += 1
            }
        }
        return completed
    }
}

enum TimetableTimeSlot {
    private static let times: [(startHour: Int, startMinute: Int, endHour: Int, endMinute: Int)] = [
        (8, 0, 8, 45), (8, 50, 9, 35), (10, 5, 10, 50), (10, 55, 11, 40),
        (13, 40, 14, 25), (14, 30, 15, 15), (15, 35, 16, 20), (16, 25, 17, 10),
        (18, 0, 18, 45), (18, 50, 19, 35), (19, 40, 20, 25), (20, 30, 21, 15)
    ]

    static func endDate(on date: Date, section: Int) -> Date? {
        guard section >= 1, section <= times.count else { return nil }
        let slot = times[section - 1]
        var components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        components.hour = slot.endHour
        components.minute = slot.endMinute
        components.second = 0
        return Calendar.current.date(from: components)
    }
}

enum TimetableDateText {
    static func monthTitle(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return "\(c.year ?? 0)年\(c.month ?? 0)月"
    }

    static func yearTitle(_ date: Date) -> String {
        let year = Calendar.current.component(.year, from: date)
        return "\(year)年"
    }

    static func dayTitle(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day, .weekday], from: date)
        let weekday = weekdayName(c.weekday ?? 1)
        return "\(c.month ?? 0)月\(c.day ?? 0)日 \(weekday)"
    }

    static func shortDay(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 0)月\(c.day ?? 0)日"
    }

    static func weekdayName(_ calendarWeekday: Int) -> String {
        switch calendarWeekday {
        case 1: return "周日"
        case 2: return "周一"
        case 3: return "周二"
        case 4: return "周三"
        case 5: return "周四"
        case 6: return "周五"
        case 7: return "周六"
        default: return ""
        }
    }

    static func courseWeekday(_ day: Int) -> String {
        switch day {
        case 1: return "周一"
        case 2: return "周二"
        case 3: return "周三"
        case 4: return "周四"
        case 5: return "周五"
        case 6: return "周六"
        case 7: return "周日"
        default: return ""
        }
    }
}

struct TimetableProgressSubject: Identifiable {
    let id: String
    let name: String
    let completedPeriods: Int
    let totalPeriods: Int
    let firstDate: Date
    let firstSection: Int

    var progress: Double {
        guard totalPeriods > 0 else { return 0 }
        return min(max(Double(completedPeriods) / Double(totalPeriods), 0), 1)
    }

    var remainingPeriods: Int { max(totalPeriods - completedPeriods, 0) }
}

struct TimetableProgressLevel: Identifiable {
    let id: String
    let kind: TimetableProgressLevelKind
    let title: String
    let subtitle: String
    let completedPeriods: Int
    let totalPeriods: Int
    let subjects: [TimetableProgressSubject]

    var progress: Double {
        guard totalPeriods > 0 else { return 0 }
        return min(max(Double(completedPeriods) / Double(totalPeriods), 0), 1)
    }

    var percentText: String {
        "\(Int((progress * 100).rounded()))%"
    }
}

enum TimetableCoursePalette {
    private static let colors: [Color] = [
        Color(hex: 0x7C6CF0), Color(hex: 0x3D8B37), Color(hex: 0xC9A227), Color(hex: 0xC25B6E),
        Color(hex: 0x2E7BA6), Color(hex: 0x8D7B66), Color(hex: 0x2E8B7B), Color(hex: 0xC07221)
    ]

    static func color(for course: Course) -> Color {
        if course.isExam { return .orange }
        if course.isLocal { return .blue }
        let seed = course.name.unicodeScalars.reduce(0) { (($0 &* 31) &+ Int($1.value)) & 0x7FFFFFFF }
        return colors[seed % colors.count]
    }
}

private struct TimetableSubjectAggregate {
    var name: String
    var completed: Int
    var total: Int
    var firstDate: Date
    var firstSection: Int
}

extension AppModel {
    /// 当前展示课程在所选学期内的全部课节（含本地新增；是否含考试可配置）。
    func allTimetableSessions(includeExams: Bool = true) -> [TimetableSession] {
        let courses = effectiveCourses.filter { includeExams || !$0.isExam }
        let maxCourseWeek = courses.map(\.weekEnd).max() ?? 1
        let lastWeek = max(maxWeek, maxCourseWeek, 1)
        var result: [TimetableSession] = []
        for (courseIndex, course) in courses.enumerated() {
            guard course.day >= 1, course.day <= 7 else { continue }
            let start = min(max(course.displaySectionStart, 1), 12)
            let end = min(max(course.displaySectionEnd, start), 12)
            for week in 1...lastWeek where inWeek(course, week: week) {
                let weekDates = dates(forWeek: week)
                guard let date = weekDates[safe: course.day - 1] else { continue }
                result.append(
                    TimetableSession(
                        id: "\(course.id)#\(courseIndex)#w\(week)",
                        course: course,
                        date: DateUtil.startOfDay(date),
                        startSection: start,
                        endSection: end
                    )
                )
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            if lhs.startSection != rhs.startSection { return lhs.startSection < rhs.startSection }
            if lhs.endSection != rhs.endSection { return lhs.endSection < rhs.endSection }
            return lhs.course.name.localizedCompare(rhs.course.name) == .orderedAscending
        }
    }

    func timetableSessions(from start: Date, to end: Date, includeExams: Bool = true) -> [TimetableSession] {
        let from = DateUtil.startOfDay(start)
        let to = DateUtil.startOfDay(end)
        return allTimetableSessions(includeExams: includeExams).filter {
            $0.date >= from && $0.date <= to
        }
    }

    /// 日期所在的教学周；不在所选学期范围内返回 nil。
    func timetableWeek(containing date: Date) -> Int? {
        let target = DateUtil.startOfDay(date)
        let lastWeek = max(maxWeek, 1)
        for week in 1...lastWeek {
            let weekDates = dates(forWeek: week)
            guard let first = weekDates.first, let last = weekDates.last else { continue }
            if target >= DateUtil.startOfDay(first), target <= DateUtil.startOfDay(last) {
                return week
            }
        }
        return nil
    }

    /// 本日/本周/本月/本学期的按科目课程进度。
    func timetableProgressLevels(now: Date = Date()) -> [TimetableProgressLevel] {
        let calendar = Calendar.current
        let sessions = allTimetableSessions(includeExams: false)
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let weekStart = DateUtil.monday(of: now)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        let monthInterval = calendar.dateInterval(of: .month, for: now)
        let monthStart = monthInterval?.start ?? today
        let monthEnd = monthInterval?.end ?? tomorrow

        let daySessions = sessions.filter { $0.date >= today && $0.date < tomorrow }
        let weekSessions = sessions.filter { $0.date >= weekStart && $0.date < weekEnd }
        let monthSessions = sessions.filter { $0.date >= monthStart && $0.date < monthEnd }

        let lastWeek = max(maxWeek, 1)
        let semesterSubtitle = ttTerm.isEmpty ? "当前学期" : "\(ttTerm) · 共\(lastWeek)周"

        return [
            makeProgressLevel(
                kind: .day,
                title: "本日",
                subtitle: TimetableDateText.dayTitle(now),
                sessions: daySessions,
                now: now
            ),
            makeProgressLevel(
                kind: .week,
                title: "本周",
                subtitle: "\(TimetableDateText.shortDay(weekStart)) - \(TimetableDateText.shortDay(DateUtil.addDays(6, to: weekStart)))",
                sessions: weekSessions,
                now: now
            ),
            makeProgressLevel(
                kind: .month,
                title: "本月",
                subtitle: TimetableDateText.monthTitle(now),
                sessions: monthSessions,
                now: now
            ),
            makeProgressLevel(
                kind: .semester,
                title: "本学期",
                subtitle: semesterSubtitle,
                sessions: sessions,
                now: now
            )
        ]
    }

    private func makeProgressLevel(
        kind: TimetableProgressLevelKind,
        title: String,
        subtitle: String,
        sessions: [TimetableSession],
        now: Date
    ) -> TimetableProgressLevel {
        var aggregates: [String: TimetableSubjectAggregate] = [:]
        for session in sessions {
            let name = session.course.name.trimmed.isEmpty ? "未命名课程" : session.course.name.trimmed
            let completed = session.completedPeriods(asOf: now)
            let total = session.periodCount
            if var aggregate = aggregates[name] {
                aggregate.completed += completed
                aggregate.total += total
                if session.date < aggregate.firstDate
                    || (session.date == aggregate.firstDate && session.startSection < aggregate.firstSection) {
                    aggregate.firstDate = session.date
                    aggregate.firstSection = session.startSection
                }
                aggregates[name] = aggregate
            } else {
                aggregates[name] = TimetableSubjectAggregate(
                    name: name,
                    completed: completed,
                    total: total,
                    firstDate: session.date,
                    firstSection: session.startSection
                )
            }
        }
        let subjects = aggregates.values
            .map { aggregate in
                TimetableProgressSubject(
                    id: aggregate.name,
                    name: aggregate.name,
                    completedPeriods: aggregate.completed,
                    totalPeriods: aggregate.total,
                    firstDate: aggregate.firstDate,
                    firstSection: aggregate.firstSection
                )
            }
            .sorted { lhs, rhs in
                if lhs.firstDate != rhs.firstDate { return lhs.firstDate < rhs.firstDate }
                if lhs.firstSection != rhs.firstSection { return lhs.firstSection < rhs.firstSection }
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            }
        let completed = subjects.reduce(0) { $0 + $1.completedPeriods }
        let total = subjects.reduce(0) { $0 + $1.totalPeriods }
        return TimetableProgressLevel(
            id: kind.rawValue,
            kind: kind,
            title: title,
            subtitle: subtitle,
            completedPeriods: completed,
            totalPeriods: total,
            subjects: subjects
        )
    }
}
