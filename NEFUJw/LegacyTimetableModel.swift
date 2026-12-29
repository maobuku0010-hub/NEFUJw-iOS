import Foundation
import Combine

enum LegacyTimetableKind: String, CaseIterable, Identifiable {
    case className = "xx04"
    case teacher = "jg0101"
    case classroom = "jx0601"
    case course = "jx02"
    case student = "xs0101"
    case major = "zy"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .className: return "按行政班级"
        case .teacher: return "按教师"
        case .classroom: return "按教室"
        case .course: return "按课程"
        case .student: return "按学生"
        case .major: return "按专业"
        }
    }

    var searchPlaceholder: String {
        switch self {
        case .className: return "输入班级名称或编号"
        case .teacher: return "输入教师姓名或工号"
        case .classroom: return "输入教室名称或编号"
        case .course: return "输入课程名称或课程号"
        case .student: return "输入学生姓名或学号"
        case .major: return "输入专业名称或专业代码"
        }
    }

    var searchPath: String {
        switch self {
        case .className: return "/pklbAction.do?method=queryBjCx"
        case .teacher: return "/pklbAction.do?method=queryJgCx"
        case .classroom: return "/pklbAction.do?method=queryJsCx"
        case .course: return "/pklbAction.do?method=queryKcCx"
        case .student: return "/pklbAction.do?method=queryXsCx"
        case .major: return "/pklbAction.do?method=queryZyCx"
        }
    }

    var searchField: String {
        switch self {
        case .className: return "bjxx"
        case .teacher: return "jgxx"
        case .classroom: return "jsxx"
        case .course: return "kcxx"
        case .student: return "xsxx"
        case .major: return "zyxx"
        }
    }

    var searchUsesTerm: Bool {
        switch self {
        case .teacher, .course: return true
        default: return false
        }
    }
}

struct LegacyTimetableCandidate: Identifiable, Hashable {
    let kind: LegacyTimetableKind
    let queryID: String
    let name: String
    let detail: String
    let year: String

    var id: String { "\(kind.rawValue)|\(queryID)|\(year)" }
}

struct LegacyTimetableRow: Identifiable {
    let id: String
    let fields: [String: String]
    let weekday: Int?
    let periods: [Int]
    let startPeriod: Int?
    let endPeriod: Int?

    init(index: Int, raw: [String: Any]) {
        var parsed: [String: String] = [:]
        for (key, value) in raw {
            parsed[key] = Parser.string(value)
        }
        self.fields = parsed

        let code = (parsed["KCSJ"] ?? "").trimmed
        var day: Int?
        var parsedPeriods: [Int] = []
        if code.count >= 5, code.count % 2 == 1, code.allSatisfy({ $0.isNumber }) {
            let chars = Array(code)
            let parsedDay = Int(String(chars[0]))
            if let parsedDay = parsedDay, (1...7).contains(parsedDay) {
                var index = 1
                var tokens: [Int] = []
                var valid = true
                while index + 1 < chars.count {
                    guard let token = Int(String(chars[index...index + 1])),
                          token >= 1,
                          token <= 20 else {
                        valid = false
                        break
                    }
                    tokens.append(token)
                    index += 2
                }
                if valid, !tokens.isEmpty {
                    day = parsedDay
                    parsedPeriods = tokens
                }
            }
        }
        self.weekday = day
        self.periods = parsedPeriods
        self.startPeriod = parsedPeriods.first
        self.endPeriod = parsedPeriods.last

        let indexValue = parsed["ind"] ?? "\(index)"
        let offering = parsed["jx0404id"] ?? ""
        self.id = "\(index)|\(offering)|\(code)|\(indexValue)"
    }

    func value(_ key: String) -> String {
        (fields[key] ?? "").trimmed
    }

    var courseName: String { value("kcmc") }

    var timeLabel: String {
        if let weekday = weekday, !periods.isEmpty {
            let day = Self.weekdayName(weekday)
            if periods.count == 1, let only = periods.first {
                return "\(day) 第\(only)节"
            }
            let consecutive = zip(periods, periods.dropFirst()).allSatisfy { pair in
                pair.1 == pair.0 + 1
            }
            if consecutive, let first = periods.first, let last = periods.last {
                return "\(day) 第\(first)-\(last)节"
            }
            return "\(day) 第" + periods.map(String.init).joined(separator: "、") + "节"
        }
        let raw = value("KCSJ")
        return raw.isEmpty ? "" : raw
    }

    var weekLabel: String {
        var result = value("KKZC")
        if !result.isEmpty && !result.contains("周") {
            result += "周"
        }
        let parity = value("SJBZ")
        if !parity.isEmpty && parity != "全部" && parity != "全周" {
            result += result.isEmpty ? parity : "（\(parity)）"
        }
        return result
    }

    var infoRows: [(label: String, value: String)] {
        var result: [(label: String, value: String)] = []
        func append(_ label: String, _ key: String) {
            let text = value(key)
            if !text.isEmpty {
                result.append((label: label, value: text))
            }
        }

        append("教师", "jg0101mc")
        append("地点", "jx0601mc")
        append("班级", "ktmc")

        var classParts: [String] = []
        let attribute = value("kcsx")
        let nature = value("kcxz")
        if !attribute.isEmpty { classParts.append(attribute) }
        if !nature.isEmpty { classParts.append(nature) }
        if !classParts.isEmpty {
            result.append((label: "课程", value: classParts.joined(separator: " · ")))
        }

        append("院系", "Jsdw")
        return result
    }

    var footnote: String {
        var parts: [String] = []
        let group = value("fzmc")
        if !group.isEmpty { parts.append("分组 \(group)") }

        var hours: [String] = []
        let lecture = value("xs0")
        let practice = value("xs1")
        let experiment = value("xs2")
        if !lecture.isEmpty { hours.append("讲课 \(lecture)") }
        if !practice.isEmpty { hours.append("实践 \(practice)") }
        if !experiment.isEmpty { hours.append("实验 \(experiment)") }
        if !hours.isEmpty { parts.append("学时 " + hours.joined(separator: "/")) }

        let code = value("jx0404id")
        if !code.isEmpty { parts.append("开课编号 \(code)") }
        return parts.joined(separator: " · ")
    }

    var sortWeekday: Int { weekday ?? 8 }
    var sortStart: Int { startPeriod ?? 99 }
    var sortEnd: Int { endPeriod ?? 99 }

    static func weekdayName(_ day: Int?) -> String {
        let names = ["", "周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        guard let day = day, names.indices.contains(day) else { return "时间待定" }
        return names[day]
    }
}

struct LegacyTimetableDaySection: Identifiable {
    let id: String
    let title: String
    let rows: [LegacyTimetableRow]
}

enum LegacyTimetableGrouping {
    static func sections(from rows: [LegacyTimetableRow]) -> [LegacyTimetableDaySection] {
        guard !rows.isEmpty else { return [] }
        let known = rows.filter { $0.weekday != nil }.sorted(by: rowOrder)
        let unknown = rows.filter { $0.weekday == nil }.sorted(by: rowOrder)
        var sections: [LegacyTimetableDaySection] = []
        for day in 1...7 {
            let dayRows = known.filter { $0.weekday == day }
            if !dayRows.isEmpty {
                sections.append(
                    LegacyTimetableDaySection(
                        id: "day-\(day)",
                        title: LegacyTimetableRow.weekdayName(day),
                        rows: dayRows
                    )
                )
            }
        }
        if !unknown.isEmpty {
            sections.append(
                LegacyTimetableDaySection(id: "day-unknown", title: "时间待定", rows: unknown)
            )
        }
        return sections
    }

    private static func rowOrder(_ lhs: LegacyTimetableRow, _ rhs: LegacyTimetableRow) -> Bool {
        if lhs.sortWeekday != rhs.sortWeekday { return lhs.sortWeekday < rhs.sortWeekday }
        if lhs.sortStart != rhs.sortStart { return lhs.sortStart < rhs.sortStart }
        if lhs.sortEnd != rhs.sortEnd { return lhs.sortEnd < rhs.sortEnd }
        if lhs.courseName != rhs.courseName {
            return lhs.courseName.localizedCompare(rhs.courseName) == .orderedAscending
        }
        return lhs.id < rhs.id
    }
}

@MainActor
final class LegacyTimetableViewModel: ObservableObject {
    @Published var kind: LegacyTimetableKind = .className

    @Published var metaLoading = false
    @Published var metaLoaded = false
    @Published var metaError: String?
    @Published var loginExpired = false
    @Published var termOptions: [TermOption] = []
    @Published var modeOptions: [TermOption] = []
    @Published var selectedTerm = ""
    @Published var selectedMode = ""

    @Published var keyword = ""
    @Published var candidates: [LegacyTimetableCandidate] = []
    @Published var selectedCandidate: LegacyTimetableCandidate?
    @Published var searchLoading = false
    @Published var searchError: String?

    @Published var weekStart = ""
    @Published var weekEnd = ""
    @Published var loading = false
    @Published var error: String?
    @Published var hasQueried = false
    @Published var rows: [LegacyTimetableRow] = []
    @Published var totalCount = 0
    @Published var resultNotice: String?
    @Published var resultKind: LegacyTimetableKind?
    @Published var resultTerm = ""
    @Published var resultMode = ""

    var kindOptions: [TermOption] {
        LegacyTimetableKind.allCases.map { TermOption(value: $0.rawValue, label: $0.title) }
    }

    var weekOptions: [TermOption] {
        [TermOption(value: "", label: "全部周次")] +
        (1...26).map { TermOption(value: "\($0)", label: "第\($0)周") }
    }

    var canQuery: Bool {
        selectedCandidate != nil && !loading && !searchLoading && !metaLoading
    }

    var daySections: [LegacyTimetableDaySection] {
        LegacyTimetableGrouping.sections(from: rows)
    }

    func loadMetadata(app: AppModel) async {
        guard !metaLoading else { return }
        metaLoading = true
        metaLoaded = false
        metaError = nil
        loginExpired = false
        defer {
            metaLoading = false
            metaLoaded = true
        }

        guard await app.prepareRequest() else {
            metaError = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }

        let seedTerm = !app.homeTerm.isEmpty ? app.homeTerm : app.term
        guard let url = Self.formURL(kind: .className, term: seedTerm),
              let text = await app.session.harvest(url: url, script: Scripts.legacyTimetableMeta, timeout: 30),
              let root = Parser.object(text) else {
            metaError = "旧版课表查询页加载失败，请检查网络后重试"
            return
        }

        if Parser.bool(root["login"]) {
            app.loggedIn = false
            app.sessionExpired = true
            loginExpired = true
            metaError = "登录会话已失效，请重新登录后重试"
            return
        }
        guard Parser.bool(root["hasForm"]) else {
            metaError = "未能打开旧版课表查询页，请稍后重试"
            return
        }

        let terms = Self.options(from: root["terms"])
        let modes = Self.options(from: root["modes"])
        guard !terms.isEmpty, !modes.isEmpty else {
            metaError = "未获取到课表查询的学期或时间模式选项，请稍后重试"
            return
        }
        termOptions = terms
        modeOptions = modes

        let termCandidates = [
            selectedTerm,
            app.homeTerm.isEmpty ? app.term : app.homeTerm,
            Parser.string(root["selectedTerm"]),
            terms.first?.value ?? ""
        ]
        selectedTerm = termCandidates.first(where: { candidate in
            !candidate.isEmpty && terms.contains(where: { $0.value == candidate })
        }) ?? terms.first?.value ?? ""

        let preferredMode = modes.first(where: { $0.label.contains("本部") })?.value ?? ""
        let modeCandidates = [
            selectedMode,
            preferredMode,
            Parser.string(root["selectedMode"]),
            modes.first?.value ?? ""
        ]
        selectedMode = modeCandidates.first(where: { candidate in
            !candidate.isEmpty && modes.contains(where: { $0.value == candidate })
        }) ?? modes.first?.value ?? ""
        loginExpired = false
    }

    func setKind(_ newKind: LegacyTimetableKind) {
        guard !loading, !searchLoading, newKind != kind else { return }
        kind = newKind
        keyword = ""
        candidates = []
        selectedCandidate = nil
        searchError = nil
        error = nil
        clearResults()
    }

    func search(app: AppModel) async {
        guard !searchLoading, !loading else { return }
        let query = keyword.trimmed
        guard !query.isEmpty else {
            searchError = "请输入查询关键字"
            return
        }
        if kind.searchUsesTerm && selectedTerm.isEmpty {
            searchError = "请先选择学期"
            return
        }

        searchLoading = true
        searchError = nil
        candidates = []
        selectedCandidate = nil
        error = nil
        clearResults()
        defer { searchLoading = false }

        guard await app.prepareRequest() else {
            searchError = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        loginExpired = false
        guard let url = URL(string: WebSession.base + kind.searchPath) else {
            searchError = "搜索地址异常，请稍后重试"
            return
        }
        var form: [(String, String)] = [
            ("maxRow", "20"),
            (kind.searchField, query)
        ]
        if kind.searchUsesTerm {
            form.append(("xnxq01id", selectedTerm))
        }

        guard let response = await app.session.postFormText(
            url: url,
            base: WebSession.planPreviewURL,
            form: form
        ) else {
            searchError = "搜索失败，请检查网络后重试"
            return
        }
        if response.isLogin {
            app.loggedIn = false
            app.sessionExpired = true
            loginExpired = true
            searchError = "登录会话已失效，请重新登录后重试"
            return
        }
        guard response.status == 200, let root = Parser.object(response.text) else {
            searchError = "搜索失败，请稍后重试"
            return
        }
        let rawItems = (root["list"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        let loaded = rawItems.compactMap { Self.candidate(from: $0, kind: kind) }
        candidates = loaded
        if loaded.isEmpty {
            searchError = "未找到匹配的查询对象，请尝试更具体的关键字"
        }
    }

    func select(_ candidate: LegacyTimetableCandidate) {
        guard candidate.kind == kind else { return }
        selectedCandidate = candidate
        candidates = []
        searchError = nil
        error = nil
        clearResults()
    }

    func clearSelection() {
        selectedCandidate = nil
        error = nil
        clearResults()
    }

    func query(app: AppModel) async {
        guard !loading, !searchLoading else { return }
        guard let candidate = selectedCandidate, candidate.kind == kind else {
            error = "请先搜索并选择查询对象"
            return
        }
        guard !selectedTerm.isEmpty, !selectedMode.isEmpty else {
            error = "请先选择学期和时间模式"
            return
        }
        if let start = Int(weekStart), let end = Int(weekEnd), start > end {
            error = "结束周次不能小于开始周次"
            return
        }

        loading = true
        error = nil
        loginExpired = false
        clearResults()
        resultKind = kind
        resultTerm = selectedTerm
        resultMode = selectedMode
        defer { loading = false }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        guard let url = Self.formURL(kind: kind, term: selectedTerm) else {
            error = "查询地址异常，请稍后重试"
            return
        }
        let setup = Scripts.legacyTimetableSetup(
            kind: kind.rawValue,
            queryID: candidate.queryID,
            name: candidate.name,
            year: candidate.year,
            term: selectedTerm,
            mode: selectedMode,
            startWeek: weekStart,
            endWeek: weekEnd
        )
        let text = await app.session.harvest(
            url: url,
            script: setup,
            postScript: Scripts.legacyTimetableExtract,
            readyScript: Scripts.legacyTimetableReady,
            postDelay: 12,
            timeout: 35
        )
        guard let text = text, let root = Parser.object(text) else {
            error = "课表查询超时或页面加载失败，请稍后重试"
            return
        }

        let errorCode = Parser.string(root["error"])
        if Parser.bool(root["login"]) || errorCode == "login" {
            app.loggedIn = false
            app.sessionExpired = true
            loginExpired = true
            error = "登录会话已失效，请重新登录后重试"
            return
        }
        if let message = Self.queryErrorMessage(errorCode) {
            error = message
            return
        }
        guard let rawRows = (root["rows"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else {
            error = "课表查询结果解析失败"
            return
        }

        rows = rawRows.enumerated().map { LegacyTimetableRow(index: $0.offset, raw: $0.element) }
        totalCount = max(Parser.int(root["total"]), rows.count)
        if totalCount > rows.count {
            resultNotice = "共 \(totalCount) 条，当前显示前 \(rows.count) 条（每页最多 1000 条）"
        }
        hasQueried = true
    }

    private func clearResults() {
        rows = []
        totalCount = 0
        hasQueried = false
        resultNotice = nil
        resultKind = nil
        resultTerm = ""
        resultMode = ""
    }

    private static func options(from raw: Any?) -> [TermOption] {
        let items = (raw as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        var seen = Set<String>()
        var result: [TermOption] = []
        for item in items {
            let value = Parser.string(item["value"]).trimmed
            guard !value.isEmpty, !seen.contains(value) else { continue }
            seen.insert(value)
            let label = Parser.string(item["label"]).trimmed
            result.append(TermOption(value: value, label: label.isEmpty ? value : label))
        }
        return result
    }

    private static func candidate(from item: [String: Any], kind: LegacyTimetableKind) -> LegacyTimetableCandidate? {
        let queryID: String
        let name: String
        var details: [String] = []
        var year = ""

        switch kind {
        case .className:
            queryID = Parser.string(item["xx04id"])
            name = Parser.string(item["bj"])
            let code = Parser.string(item["bh"]).trimmed
            if !code.isEmpty { details.append("编号 \(code)") }
        case .teacher:
            queryID = Parser.string(item["jg0101id"])
            name = Parser.string(item["xm"])
            let title = Parser.string(item["zc"]).trimmed
            let number = Parser.string(item["jgh"]).trimmed
            if !title.isEmpty { details.append(title) }
            if !number.isEmpty { details.append("工号 \(number)") }
        case .classroom:
            queryID = Parser.string(item["jsid"])
            name = Parser.string(item["jsmc"])
            let code = Parser.string(item["jsh"]).trimmed
            if !code.isEmpty { details.append("编号 \(code)") }
        case .course:
            queryID = Parser.string(item["jx02id"])
            name = Parser.string(item["kcmc"])
            let code = Parser.string(item["kch"]).trimmed
            if !code.isEmpty { details.append("课程号 \(code)") }
        case .student:
            queryID = Parser.string(item["xs0101id"])
            name = Parser.string(item["xm"])
            let number = Parser.string(item["xh"]).trimmed
            if !number.isEmpty { details.append("学号 \(number)") }
        case .major:
            queryID = Parser.string(item["zyid"])
            name = Parser.string(item["zymc"])
            year = Parser.string(item["ksnd"]).trimmed
            if !year.isEmpty { details.append("\(year) 级") }
            let code = Parser.string(item["zyh"]).trimmed
            if !code.isEmpty { details.append("专业代码 \(code)") }
        }

        guard !queryID.isEmpty, !name.isEmpty else { return nil }
        return LegacyTimetableCandidate(
            kind: kind,
            queryID: queryID,
            name: name,
            detail: details.joined(separator: " · "),
            year: year
        )
    }

    private static func formURL(kind: LegacyTimetableKind, term: String) -> URL? {
        guard var components = URLComponents(string: WebSession.base + "/tkglAction.do") else {
            return nil
        }
        var items: [URLQueryItem] = []
        if !term.isEmpty {
            items.append(URLQueryItem(name: "xnxq01id", value: term))
        }
        if kind == .student {
            items.append(contentsOf: [
                URLQueryItem(name: "method", value: "xskbFind"),
                URLQueryItem(name: "init", value: "1"),
                URLQueryItem(name: "isview", value: "1"),
                URLQueryItem(name: "sjms", value: "null")
            ])
        } else {
            items.append(contentsOf: [
                URLQueryItem(name: "method", value: "llsykbFind"),
                URLQueryItem(name: "init", value: "1"),
                URLQueryItem(name: "isview", value: "1"),
                URLQueryItem(name: "nologin", value: "0"),
                URLQueryItem(name: "accountType", value: "2"),
                URLQueryItem(name: "kbtype", value: kind.rawValue)
            ])
        }
        components.queryItems = items
        return components.url
    }

    private static func queryErrorMessage(_ code: String) -> String? {
        switch code {
        case "": return nil
        case "noform": return "未能打开旧版课表查询页面，请检查登录状态后重试"
        case "noresult": return "未获取到课表结果，请稍后重试"
        case "login": return "登录会话已失效，请重新登录后重试"
        default: return "课表查询失败，请稍后重试"
        }
    }

}
