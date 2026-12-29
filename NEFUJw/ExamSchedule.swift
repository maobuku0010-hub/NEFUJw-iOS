import Foundation

struct ExamScheduleItem: Identifiable {
    let id: Int
    let name: String
    let timeText: String
    let start: Date?
    let end: Date?
    let location: String
    let seat: String
    let headers: [String]
    let row: [String]

    var isUnknownTime: Bool { start == nil || end == nil }

    func isCompleted(asOf now: Date) -> Bool {
        guard let end = end else { return false }
        return end <= now
    }

    func isOngoing(asOf now: Date) -> Bool {
        guard let start = start, let end = end else { return false }
        return start <= now && now < end
    }

    var displayTime: String {
        if let start = start, let end = end {
            return CalendarHelper.formatRange(start: start, end: end)
        }
        return timeText
    }
}

enum ExamScheduleBuilder {
    static func cell(_ name: String, headers: [String], row: [String]) -> String {
        guard let index = headers.firstIndex(where: { $0.contains(name) }) else { return "" }
        return row[safe: index] ?? ""
    }

    static func makeItems(headers: [String], rows: [[String]]) -> [ExamScheduleItem] {
        rows.enumerated().map { index, row in
            let timeText = cell("考试时间", headers: headers, row: row)
            let timeRange = CalendarHelper.parseExamTime(timeText)
            let location = [cell("考试校区", headers: headers, row: row), cell("考场", headers: headers, row: row)]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return ExamScheduleItem(
                id: index,
                name: cell("课程名称", headers: headers, row: row),
                timeText: timeText,
                start: timeRange?.start,
                end: timeRange?.end,
                location: location,
                seat: cell("座位号", headers: headers, row: row),
                headers: headers,
                row: row
            )
        }
    }

    /// 下一场考试：优先选择结束时间尚未过去的场次；正在进行中的场次也会被选中。
    static func nextExam(from items: [ExamScheduleItem], asOf now: Date) -> ExamScheduleItem? {
        items
            .filter { item in
                guard item.start != nil, let end = item.end else { return false }
                return end > now
            }
            .min { lhs, rhs in
                let left = lhs.start ?? .distantFuture
                let right = rhs.start ?? .distantFuture
                if left != right { return left < right }
                return lhs.id < rhs.id
            }
    }

    /// 默认隐藏已考完的考试；开启后未来场次在前，历史场次按时间倒序排在后面。
    static func displayItems(
        from items: [ExamScheduleItem],
        showPast: Bool,
        asOf now: Date
    ) -> [ExamScheduleItem] {
        let visible = showPast ? items : items.filter { !$0.isCompleted(asOf: now) }
        let upcoming = visible.filter { item in
            guard let end = item.end else { return true }
            return end > now
        }
        let past = visible.filter { item in
            guard let end = item.end else { return false }
            return end <= now
        }

        let sortedUpcoming = upcoming.sorted { lhs, rhs in
            switch (lhs.start, rhs.start) {
            case let (left?, right?):
                if left != right { return left < right }
                return lhs.id < rhs.id
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.id < rhs.id
            }
        }
        let sortedPast = past.sorted { lhs, rhs in
            if let left = lhs.start, let right = rhs.start, left != right {
                return left > right
            }
            return lhs.id < rhs.id
        }
        return sortedUpcoming + sortedPast
    }

    static func countdownText(for item: ExamScheduleItem, asOf now: Date) -> String {
        guard let start = item.start, let end = item.end else { return "" }
        if start <= now, now < end { return "正在进行" }
        let remaining = start.timeIntervalSince(now)
        if remaining <= 60 { return "即将开始" }
        let totalMinutes = Int(remaining / 60)
        if totalMinutes < 60 {
            return "还有 \(totalMinutes) 分钟"
        }
        let hours = totalMinutes / 60
        if hours < 24 {
            let minutes = totalMinutes % 60
            return minutes > 0 ? "还有 \(hours) 小时 \(minutes) 分钟" : "还有 \(hours) 小时"
        }
        let days = hours / 24
        let remainingHours = hours % 24
        return remainingHours > 0 ? "还有 \(days) 天 \(remainingHours) 小时" : "还有 \(days) 天"
    }
}
