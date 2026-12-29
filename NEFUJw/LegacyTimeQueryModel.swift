import Foundation
import Combine

@MainActor
final class LegacyTimeQueryViewModel: ObservableObject {
    @Published var metaLoading = false
    @Published var metaLoaded = false
    @Published var metaError: String?
    @Published var loginExpired = false
    @Published var termOptions: [TermOption] = []
    @Published var modeOptions: [TermOption] = []
    @Published var selectedTerm = ""
    @Published var selectedMode = ""

    @Published var weekStart = ""
    @Published var weekEnd = ""
    @Published var weekdayStart = ""
    @Published var weekdayEnd = ""
    @Published var periodStart = ""
    @Published var periodEnd = ""
    @Published var courseName = ""

    @Published var loading = false
    @Published var error: String?
    @Published var hasQueried = false
    @Published var rows: [LegacyTimetableRow] = []
    @Published var totalCount = 0
    @Published var resultNotice: String?
    @Published var resultTerm = ""
    @Published var resultMode = ""
    @Published var resultWeekStart = ""
    @Published var resultWeekEnd = ""
    @Published var resultWeekdayStart = ""
    @Published var resultWeekdayEnd = ""
    @Published var resultPeriodStart = ""
    @Published var resultPeriodEnd = ""
    @Published var resultCourseName = ""

    init(modeOptions: [TermOption]) {
        self.modeOptions = modeOptions
        self.selectedMode = modeOptions.first(where: { $0.label.contains("本部") })?.value
            ?? modeOptions.first?.value
            ?? ""
    }

    var weekOptions: [TermOption] {
        [TermOption(value: "", label: "全部周次")] +
        (1...26).map { TermOption(value: "\($0)", label: "第\($0)周") }
    }

    var weekdayOptions: [TermOption] {
        let names = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
        return [TermOption(value: "", label: "全部星期")] +
            (1...7).map { TermOption(value: "\($0)", label: names[$0 - 1]) }
    }

    var periodOptions: [TermOption] {
        [TermOption(value: "", label: "全部节次")] +
            (1...12).map {
                TermOption(
                    value: String(format: "%02d", $0),
                    label: "第\($0)节"
                )
            }
    }

    var canQuery: Bool {
        !loading && !metaLoading && !selectedTerm.isEmpty && !selectedMode.isEmpty
    }

    var daySections: [LegacyTimetableDaySection] {
        LegacyTimetableGrouping.sections(from: rows)
    }

    var modeLabel: String {
        modeOptions.first(where: { $0.value == resultMode })?.label ?? resultMode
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

        var initialMode = selectedMode
        if initialMode.isEmpty {
            initialMode = modeOptions.first(where: { $0.label.contains("本部") })?.value
                ?? modeOptions.first?.value
                ?? ""
        }
        guard !initialMode.isEmpty else {
            metaError = "无法获取按时间查询的时间模式，请返回上一页重试"
            return
        }

        let seedTerm = app.homeTerm.isEmpty ? app.term : app.homeTerm
        guard let url = Self.formURL(term: seedTerm, mode: initialMode),
              let text = await app.session.harvest(url: url, script: Scripts.legacyTimeMeta, timeout: 30),
              let root = Parser.object(text) else {
            metaError = "按时间查询页面加载失败，请检查网络后重试"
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
            metaError = "未能打开按时间查询页面，请稍后重试"
            return
        }

        let terms = Self.options(from: root["terms"])
        let modes = Self.options(from: root["modes"])
        guard !terms.isEmpty else {
            metaError = "未获取到按时间查询的学期选项，请稍后重试"
            return
        }
        termOptions = terms
        if !modes.isEmpty {
            modeOptions = modes
        }
        guard !modeOptions.isEmpty else {
            metaError = "未获取到按时间查询的时间模式，请稍后重试"
            return
        }

        let termCandidates = [
            selectedTerm,
            app.homeTerm,
            app.term,
            Parser.string(root["selectedTerm"]),
            terms.first?.value ?? ""
        ]
        selectedTerm = Self.pick(termCandidates, from: terms) ?? terms.first?.value ?? ""

        let preferredMode = modeOptions.first(where: { $0.label.contains("本部") })?.value ?? ""
        let modeCandidates = [
            selectedMode,
            preferredMode,
            Parser.string(root["selectedMode"]),
            modeOptions.first?.value ?? ""
        ]
        selectedMode = Self.pick(modeCandidates, from: modeOptions) ?? modeOptions.first?.value ?? ""
        loginExpired = false
    }

    func query(app: AppModel) async {
        guard !loading else { return }
        guard !selectedTerm.isEmpty, !selectedMode.isEmpty else {
            error = "请先选择学期和时间模式"
            return
        }
        if let start = Int(weekStart), let end = Int(weekEnd), start > end {
            error = "结束周次不能小于开始周次"
            return
        }
        if let start = Int(weekdayStart), let end = Int(weekdayEnd), start > end {
            error = "结束星期不能小于开始星期"
            return
        }
        if let start = Int(periodStart), let end = Int(periodEnd), start > end {
            error = "结束节次不能小于开始节次"
            return
        }

        loading = true
        error = nil
        loginExpired = false
        clearResults()
        resultTerm = selectedTerm
        resultMode = selectedMode
        resultWeekStart = weekStart
        resultWeekEnd = weekEnd
        resultWeekdayStart = weekdayStart
        resultWeekdayEnd = weekdayEnd
        resultPeriodStart = periodStart
        resultPeriodEnd = periodEnd
        resultCourseName = courseName.trimmed
        defer { loading = false }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        guard let url = Self.formURL(term: selectedTerm, mode: selectedMode) else {
            error = "查询地址异常，请稍后重试"
            return
        }
        let setup = Scripts.legacyTimeSetup(
            term: selectedTerm,
            mode: selectedMode,
            startWeek: weekStart,
            endWeek: weekEnd,
            weekdayStart: weekdayStart,
            weekdayEnd: weekdayEnd,
            periodStart: periodStart,
            periodEnd: periodEnd,
            courseName: courseName.trimmed
        )
        let text = await app.session.harvest(
            url: url,
            script: setup,
            postScript: Scripts.legacyTimeExtract,
            readyScript: Scripts.legacyTimeReady,
            postDelay: 20,
            timeout: 45
        )
        guard let text = text, let root = Parser.object(text) else {
            error = "按时间查询超时或页面加载失败，请稍后重试"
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
            error = "按时间查询结果解析失败"
            return
        }

        rows = rawRows.enumerated().map { LegacyTimetableRow(index: $0.offset, raw: $0.element) }
        totalCount = max(Parser.int(root["total"]), rows.count)
        if totalCount > rows.count {
            resultNotice = "共 \(totalCount) 条，当前显示前 \(rows.count) 条；可缩小星期或节次范围，或打开旧版网页版查看全部。"
        }
        hasQueried = true
    }

    private func clearResults() {
        rows = []
        totalCount = 0
        hasQueried = false
        resultNotice = nil
    }

    private static func formURL(term: String, mode: String) -> URL? {
        guard var components = URLComponents(string: WebSession.base + "/tkglAction.do") else {
            return nil
        }
        var items = [
            URLQueryItem(name: "method", value: "tzkb"),
            URLQueryItem(name: "first", value: "yes"),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "findType", value: "cx"),
            URLQueryItem(name: "nologin", value: "0")
        ]
        if !mode.isEmpty {
            items.append(URLQueryItem(name: "kbjcmsid", value: mode))
        }
        if !term.isEmpty {
            items.append(URLQueryItem(name: "xnxqh", value: term))
        }
        components.queryItems = items
        return components.url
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

    private static func pick(_ candidates: [String], from options: [TermOption]) -> String? {
        candidates.first(where: { candidate in
            !candidate.isEmpty && options.contains(where: { $0.value == candidate })
        })
    }

    private static func queryErrorMessage(_ code: String) -> String? {
        switch code {
        case "": return nil
        case "noform": return "未能打开旧版按时间查询页面，请检查登录状态后重试"
        case "noresult": return "未获取到按时间查询结果，请稍后重试"
        case "login": return "登录会话已失效，请重新登录后重试"
        default: return "按时间查询失败，请稍后重试"
        }
    }
}
