import Foundation
import EventKit

// MARK: - 日期与学期锚点

enum DateUtil {
    static var calendar: Calendar { Calendar.current }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// 所在周的周一（00:00）。
    static func monday(of date: Date) -> Date {
        let weekday = calendar.component(.weekday, from: date) // 1=周日 … 7=周六
        let daysFromMonday = (weekday + 5) % 7
        return startOfDay(calendar.date(byAdding: .day, value: -daysFromMonday, to: date) ?? date)
    }

    static func addDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func daysBetween(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(from), to: startOfDay(to)).day ?? 0
    }

    /// 解析 "2026-2027-2" 或 "2026-2027学年第二学期" 为 (学年起始年, 学期)。
    static func parseTerm(_ term: String) -> (startYear: Int, semester: Int)? {
        let text = term.trimmed
        guard !text.isEmpty else { return nil }
        if let g = captures(pattern: #"(20\d{2})\s*-\s*20\d{2}\s*[-—/]?\s*([12])(?!\d)"#, in: text),
           g.count >= 2, let year = Int(g[0]), let semester = Int(g[1]) {
            return (year, semester)
        }
        if let g = captures(pattern: #"(20\d{2})\s*-\s*20\d{2}.*?第\s*([一二])\s*学期"#, in: text),
           g.count >= 2, let year = Int(g[0]) {
            return (year, g[1] == "一" ? 1 : 2)
        }
        return nil
    }

    /// 所选学期首周周一：第一学期取 8 月 31 日、第二学期取次年 3 月 1 日所在周的周一。
    static func anchor(forTerm term: String) -> Date? {
        guard let parsed = parseTerm(term) else { return nil }
        var comps = DateComponents()
        if parsed.semester == 1 {
            comps.year = parsed.startYear
            comps.month = 8
            comps.day = 31
        } else {
            comps.year = parsed.startYear + 1
            comps.month = 3
            comps.day = 1
        }
        guard let date = calendar.date(from: comps) else { return nil }
        return monday(of: date)
    }

    /// 根据周次与首周周一计算第 week 周第 day 天（day 1=周一）。
    static func date(anchor: Date, week: Int, day: Int) -> Date {
        addDays((week - 1) * 7 + (day - 1), to: anchor)
    }

    /// 相对首周周一的教学周（1 起）。锚点为空返回 0。
    static func week(of date: Date, anchor: Date?) -> Int {
        guard let anchor else { return 0 }
        let days = daysBetween(anchor, date)
        let week = days >= 0 ? days / 7 + 1 : 1
        return min(max(week, 1), 30)
    }

    static func realWeek(anchor: Date?, now: Date = Date()) -> Int {
        guard let anchor else { return 1 }
        let days = daysBetween(anchor, now)
        let week = days >= 0 ? days / 7 + 1 : 1
        return min(max(week, 1), 30)
    }

    /// 常用正则捕获（返回各分组）。
    static func captures(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        var groups: [String] = []
        for i in 1..<match.numberOfRanges {
            let range = match.range(at: i)
            groups.append(range.location == NSNotFound ? "" : ns.substring(with: range))
        }
        return groups
    }
}

// MARK: - 考试时间解析与系统日历

enum CalendarHelper {

    struct AddResult {
        let ok: Bool
        let message: String
    }

    /// 从考试时间文本提取日期（用于把考试映射到课表的星期与教学周）。
    static func parseExamDate(_ text: String) -> Date? {
        parseExamTime(text)?.start
    }

    /// 从考试节次文本提取起止小节。
    static func parseExamSections(_ text: String) -> (start: Int, end: Int)? {
        parseSectionRange(text)
    }

    /// 解析考试起止时间。支持 "2026-01-05" / "2026/1/5" / "2026年1月5日"，
    /// 可带 "08:00-10:00" 或节次；无法识别返回 nil。
    static func parseExamTime(_ text: String) -> (start: Date, end: Date)? {
        guard let date = parseDate(text) else { return nil }
        if let times = parseClockRange(text) {
            var start = date
            var end = date
            start = setTime(date, hour: times.0, minute: times.1)
            end = setTime(date, hour: times.2, minute: times.3)
            if end <= start { end = start.addingTimeInterval(90 * 60) }
            return (start, end)
        }
        if let sections = parseSectionRange(text) {
            let (h, m) = sectionStart(sections.start)
            let start = setTime(date, hour: h, minute: m)
            let spans = min(max(sections.end - sections.start + 1, 2), 12)
            let minutes = spans * 45 + (spans / 2) * 10
            let end = start.addingTimeInterval(Double(minutes) * 60)
            return (start, end)
        }
        let start = setTime(date, hour: 9, minute: 0)
        return (start, start.addingTimeInterval(2 * 60 * 60))
    }

    static func formatRange(start: Date, end: Date) -> String {
        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "zh_CN")
        dayFormatter.dateFormat = "M月d日"
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "zh_CN")
        timeFormatter.dateFormat = "HH:mm"
        return "\(dayFormatter.string(from: start)) \(timeFormatter.string(from: start))-\(timeFormatter.string(from: end))"
    }

    private static func parseDate(_ text: String) -> Date? {
        let patterns = [
            #"(\d{4})\s*[-/.]\s*(\d{1,2})\s*[-/.]\s*(\d{1,2})"#,
            #"(\d{4})\s*年\s*(\d{1,2})\s*月\s*(\d{1,2})\s*日?"#
        ]
        for pattern in patterns {
            guard let groups = DateUtil.captures(pattern: pattern, in: text),
                  groups.count >= 3,
                  let year = Int(groups[0]),
                  let month = Int(groups[1]),
                  let day = Int(groups[2]),
                  (1...12).contains(month), (1...31).contains(day) else { continue }
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = 0
            comps.minute = 0
            guard let date = Calendar.current.date(from: comps) else { continue }
            let check = Calendar.current.dateComponents([.year, .month, .day], from: date)
            if check.year == year, check.month == month, check.day == day {
                return date
            }
        }
        return nil
    }

    /// 匹配 HH:mm-HH:mm 或 HH:mm~HH:mm。
    private static func parseClockRange(_ text: String) -> (Int, Int, Int, Int)? {
        guard let g = DateUtil.captures(
            pattern: #"(\d{1,2})\s*[:：]\s*(\d{2})\s*[-~—至]\s*(\d{1,2})\s*[:：]\s*(\d{2})"#,
            in: text
        ), g.count >= 4,
           let sh = Int(g[0]), let sm = Int(g[1]), let eh = Int(g[2]), let em = Int(g[3]),
           (0...23).contains(sh), (0...23).contains(eh),
           (0...59).contains(sm), (0...59).contains(em) else { return nil }
        return (sh, sm, eh, em)
    }

    /// 匹配 "第1-2节" / "1-4节" / "第3节" / 连写 "0506节"、"050607节"。
    private static func parseSectionRange(_ text: String) -> (start: Int, end: Int)? {
        if let g = DateUtil.captures(pattern: #"(?<!\d)((?:0[1-9]|1[0-2]){2,})\s*节"#, in: text),
           let sequence = g.first {
            var values: [Int] = []
            var index = sequence.startIndex
            while index < sequence.endIndex {
                let next = sequence.index(index, offsetBy: 2, limitedBy: sequence.endIndex) ?? sequence.endIndex
                if let value = Int(sequence[index..<next]) { values.append(value) }
                index = next
            }
            if values.count >= 2, values.allSatisfy({ (1...12).contains($0) }) {
                return (values.first!, values.last!)
            }
        }
        if let g = DateUtil.captures(pattern: #"第?\s*(\d{1,2})\s*[-~—至]\s*(\d{1,2})\s*节"#, in: text),
           g.count >= 2, let a = Int(g[0]), let b = Int(g[1]), (1...12).contains(a), b >= a {
            return (a, b)
        }
        if let g = DateUtil.captures(pattern: #"第\s*(\d{1,2})\s*节"#, in: text),
           let a = Int(g.first ?? ""), (1...12).contains(a) {
            return (a, a)
        }
        return nil
    }

    private static func sectionStart(_ section: Int) -> (Int, Int) {
        switch section {
        case 1: return (8, 0)
        case 2: return (8, 45)
        case 3: return (10, 0)
        case 4: return (10, 45)
        case 5: return (14, 0)
        case 6: return (14, 45)
        case 7: return (16, 0)
        case 8: return (16, 45)
        case 9: return (19, 0)
        case 10: return (19, 45)
        case 11: return (20, 40)
        case 12: return (21, 25)
        default: return (8, 0)
        }
    }

    private static func setTime(_ date: Date, hour: Int, minute: Int) -> Date {
        let start = Calendar.current.startOfDay(for: date)
        return Calendar.current.date(byAdding: .minute, value: hour * 60 + minute, to: start) ?? start
    }

    // MARK: EventKit

    @MainActor
    static func addExamEvent(
        title: String,
        location: String,
        notes: String,
        start: Date,
        end: Date
    ) async -> AddResult {
        let store = EKEventStore()
        let granted = await requestAccess(store)
        guard granted else {
                return AddResult(ok: false, message: "没有日历权限，请在系统设置中允许“Linda教务”访问日历")
        }
        let calendar = store.defaultCalendarForNewEvents
            ?? store.calendars(for: .event).first(where: { $0.allowsContentModifications })
        guard let calendar else {
            return AddResult(ok: false, message: "未找到可写的系统日历")
        }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.location = location
        event.notes = notes
        event.startDate = start
        event.endDate = end
        event.calendar = calendar
        event.addAlarm(EKAlarm(relativeOffset: -24 * 60 * 60))
        do {
            try store.save(event, span: .thisEvent, commit: true)
            return AddResult(ok: true, message: "已写入系统日历：\(formatRange(start: start, end: end))")
        } catch {
            return AddResult(ok: false, message: "写入日历失败：\(error.localizedDescription)")
        }
    }

    @MainActor
    private static func requestAccess(_ store: EKEventStore) async -> Bool {
        if #available(iOS 17.0, *) {
            do {
                return try await store.requestFullAccessToEvents()
            } catch {
                return false
            }
        } else {
            return await withCheckedContinuation { continuation in
                store.requestAccess(to: .event) { granted, _ in
                    continuation.resume(returning: granted)
                }
            }
        }
    }
}
