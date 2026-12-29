import Combine
import Foundation

struct ClassroomFilters: Equatable {
    var xnxqh = ""
    var jyms = "0"
    var kbjcmsid = ""
    var xqbh = ""
    var jxqbh = ""
    var jxlbh = ""
    var jsbh = ""
    var jslx = ""
    var bjfh = "="
    var rnrs = ""
    var yx = ""
    var selectZc = ""
    var selectXq = "1,2,3,4,5,6,7"
    var selectJc = "0102,0304,0506,0708,0910,1112"
    var startDate = ""
    var endDate = ""
}

struct ClassroomFormOptions {
    let terms: [TermOption]
    let modes: [TermOption]
    let campuses: [TermOption]
    let roomTypes: [TermOption]
    let operators: [TermOption]
    let units: [TermOption]
    let defaults: ClassroomFilters
}

struct ClassroomColumn: Identifiable {
    let id: String
    let dayLabel: String
    let sectionLabel: String
    let tdvalue: String
    let timeRange: String
}

struct ClassroomRoom: Identifiable {
    let id: String
    let name: String
    let roomCode: String
    let roomType: String
    let seats: String
    let cells: [[String]]
}

struct ClassroomMatrix {
    let columns: [ClassroomColumn]
    let rooms: [ClassroomRoom]
    let notice: String?
}

enum ClassroomKind {
    static let order = ["class", "exam", "borrow", "grad", "lock", "other"]

    static func shortLabel(_ kind: String) -> String {
        switch kind {
        case "class": return "上"
        case "exam": return "考"
        case "borrow": return "借"
        case "grad": return "研"
        case "lock": return "锁"
        default: return "占"
        }
    }

    static func legendLabel(_ kind: String) -> String {
        switch kind {
        case "class": return "上课"
        case "exam": return "考试"
        case "borrow": return "借用"
        case "grad": return "研究生"
        case "lock": return "锁定"
        default: return "调课/跨模式"
        }
    }
}

private let classroomWeekdayLabels = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]

private let classroomIconNameRegex = try! NSRegularExpression(pattern: #"name\s*=\s*["']([^"']+)["']"#)
private let classroomTagRegex = try! NSRegularExpression(pattern: #"<[^>]+>"#)

private let classroomIconMap: [String: String] = [
    "shangke": "class",
    "kaoshi": "exam",
    "jieyong": "borrow",
    "suoding": "lock",
    "kuamoshi": "other",
    "linshitiaoke": "other",
    "gudingtiaoke": "other"
]

@MainActor
final class ClassroomUsageViewModel: ObservableObject {
    @Published var formOptions: ClassroomFormOptions?
    @Published var filters = ClassroomFilters()
    @Published var matrix: ClassroomMatrix?
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?
    @Published var loginExpired = false
    @Published var queryID = UUID()
    @Published var areaOptions: [TermOption] = [TermOption(value: "", label: "全部功能区")]
    @Published var buildingOptions: [TermOption] = [TermOption(value: "", label: "全部教学楼")]
    @Published var roomOptions: [TermOption] = [TermOption(value: "", label: "全部教室")]
    @Published var linkedLoading = false
    @Published var linkedError: String?

    private var linkedGeneration = 0

    func start(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        loginExpired = false
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        guard let json = await app.session.harvest(
            url: WebSession.classroomURL,
            script: Scripts.classroomFormOptions
        ), let root = Parser.object(json) else {
            error = "教室查询条件加载失败，请检查网络后重试"
            return
        }
        if Parser.bool(root["isLogin"]) {
            app.loggedIn = false
            app.sessionExpired = true
            loginExpired = true
            error = "登录会话已失效，请重新登录"
            return
        }
        guard let options = parseClassroomFormOptions(root), let firstTerm = options.terms.first else {
            error = "未获取到教室查询条件，请重新登录后重试"
            loginExpired = true
            app.loggedIn = false
            return
        }
        formOptions = options
        filters = options.defaults
        if filters.xnxqh.isEmpty {
            filters.xnxqh = firstTerm.value
        }
        _ = await fetchMatrix(app: app)
    }

    func query(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        loginExpired = false
        defer { loading = false }

        guard formOptions != nil else {
            error = "请先加载教室查询条件"
            return
        }
        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        _ = await fetchMatrix(app: app)
    }

    func refreshLinkedOptions(app: AppModel, filter: ClassroomFilters) async {
        linkedGeneration += 1
        let generation = linkedGeneration
        linkedLoading = true
        linkedError = nil

        let areaParams: [(String, String)] = [
            ("xqid", filter.xqbh),
            ("requestType", "jxq")
        ]
        let buildingParams: [(String, String)]
        if filter.jxqbh.trimmed.isEmpty {
            buildingParams = [("xqid", filter.xqbh), ("requestType", "jxl")]
        } else {
            buildingParams = [
                ("gnqid", filter.jxqbh),
                ("xqid", filter.xqbh),
                ("requestType", "gnq")
            ]
        }
        let roomParams: [(String, String)] = [
            ("xqid", filter.xqbh),
            ("gnqid", filter.jxqbh),
            ("jxlid", filter.jxlbh),
            ("jslx", filter.jslx),
            ("requestType", "newjs")
        ]
        let oldRoomParams: [(String, String)] = [
            ("xqid", filter.xqbh),
            ("gnqid", filter.jxqbh),
            ("jxlid", filter.jxlbh),
            ("requestType", "newjs")
        ]

        let areaResult = await fetchLinkedOptions(app: app, path: "/jsxsd/kbxx/jsjy_processAjax", params: areaParams)
        if generation != linkedGeneration { return }
        if areaResult.login {
            markLoginExpired(app: app)
            linkedLoading = false
            return
        }
        let buildingResult = await fetchLinkedOptions(app: app, path: "/jsxsd/kbxx/jsjy_processAjax", params: buildingParams)
        if generation != linkedGeneration { return }
        if buildingResult.login {
            markLoginExpired(app: app)
            linkedLoading = false
            return
        }
        var roomResult = await fetchLinkedOptions(app: app, path: "/jsxsd/jsjynew/jsjy_processAjax_new", params: roomParams)
        if generation != linkedGeneration { return }
        if roomResult.login {
            markLoginExpired(app: app)
            linkedLoading = false
            return
        }
        if roomResult.options?.isEmpty ?? true {
            roomResult = await fetchLinkedOptions(app: app, path: "/jsxsd/kbxx/jsjy_processAjax", params: oldRoomParams)
            if generation != linkedGeneration { return }
            if roomResult.login {
                markLoginExpired(app: app)
                linkedLoading = false
                return
            }
        }

        var errorParts: [String] = []
        if let options = areaResult.options {
            areaOptions = [TermOption(value: "", label: "全部功能区")] + options
        } else if let error = areaResult.error {
            errorParts.append(error)
        }
        if let options = buildingResult.options {
            buildingOptions = [TermOption(value: "", label: "全部教学楼")] + options
        } else if let error = buildingResult.error {
            errorParts.append(error)
        }
        if let options = roomResult.options {
            roomOptions = [TermOption(value: "", label: "全部教室")] + options
        } else if let error = roomResult.error {
            errorParts.append(error)
        }
        linkedError = errorParts.isEmpty ? nil : errorParts.joined(separator: "；")
        linkedLoading = false
    }

    private func markLoginExpired(app: AppModel) {
        app.loggedIn = false
        app.sessionExpired = true
        loginExpired = true
        linkedError = "登录会话已失效，请重新登录"
    }

    private struct LinkedResult {
        let options: [TermOption]?
        let login: Bool
        let error: String?
    }

    private func fetchLinkedOptions(
        app: AppModel,
        path: String,
        params: [(String, String)]
    ) async -> LinkedResult {
        var components = URLComponents(string: WebSession.base + path)
        components?.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = components?.url,
              let response = await app.session.fetchText(url: url, base: WebSession.classroomURL) else {
            return LinkedResult(options: nil, login: false, error: "教室联动筛选加载失败")
        }
        if response.isLogin {
            return LinkedResult(options: nil, login: true, error: nil)
        }
        guard response.status == 200 else {
            return LinkedResult(options: nil, login: false, error: "教室联动筛选加载失败（HTTP \(response.status)）")
        }
        let trimmed = response.text.trimmed
        guard !trimmed.isEmpty, !trimmed.hasPrefix("<") else {
            return LinkedResult(options: nil, login: false, error: "教室联动筛选解析失败")
        }
        guard let data = trimmed.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data),
              let array = raw as? [Any] else {
            return LinkedResult(options: nil, login: false, error: "教室联动筛选解析失败")
        }
        var seen = Set<String>()
        var options: [TermOption] = []
        for item in array {
            guard let object = item as? [String: Any] else { continue }
            let value = Parser.string(object["dm"]).trimmed
            let label = Parser.string(object["dmmc"]).trimmed
            guard !value.isEmpty, !seen.contains(value) else { continue }
            seen.insert(value)
            options.append(TermOption(value: value, label: label.isEmpty ? value : label))
        }
        return LinkedResult(options: options, login: false, error: nil)
    }

    private func fetchMatrix(app: AppModel) async -> Bool {
        let form: [(String, String)] = [
            ("xnxqh", filters.xnxqh),
            ("xqbh", filters.xqbh),
            ("jxqbh", filters.jxqbh),
            ("jxlbh", filters.jxlbh),
            ("jsbh", filters.jsbh),
            ("jslx", filters.jslx),
            ("bjfh", filters.bjfh),
            ("rnrs", filters.rnrs),
            ("yx", filters.yx),
            ("kbjcmsid", filters.kbjcmsid),
            ("selectZc", filters.jyms == "1" ? "" : filters.selectZc),
            ("startdate", filters.jyms == "1" ? filters.startDate : ""),
            ("enddate", filters.jyms == "1" ? filters.endDate : ""),
            ("selectXq", filters.jyms == "1" ? "" : filters.selectXq),
            ("selectJc", filters.selectJc),
            ("syjs0601id", ""),
            ("typewhere", "jszq"),
            ("qsxq", "1"),
            ("jyms", filters.jyms)
        ]
        guard let response = await app.session.postFormText(
            url: WebSession.classroomQueryURL,
            base: WebSession.classroomURL,
            form: form
        ) else {
            error = "教室使用情况查询失败，请检查网络后重试"
            return false
        }
        if response.isLogin {
            app.loggedIn = false
            app.sessionExpired = true
            loginExpired = true
            error = "登录会话已失效，请重新登录"
            return false
        }
        guard response.status == 200 else {
            error = "教室使用情况查询失败（HTTP \(response.status)）"
            return false
        }
        let trimmed = response.text.trimmed
        if trimmed.isEmpty {
            error = "教室使用情况查询返回为空，请稍后重试"
            return false
        }
        if trimmed.hasPrefix("<") {
            error = "教室使用情况查询异常，请稍后重试"
            return false
        }
        if trimmed.hasPrefix("{") {
            if let object = Parser.object(trimmed) {
                let message = Parser.string(object["msg"]).trimmed
                matrix = ClassroomMatrix(columns: [], rooms: [], notice: message.isEmpty ? "当前筛选条件下暂无教室占用数据" : message)
                queryID = UUID()
                loginExpired = false
                return true
            }
            error = "教室使用情况查询接口返回异常，请稍后重试"
            return false
        }
        guard let data = trimmed.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data),
              let root = raw as? [Any] else {
            error = "教室矩阵解析失败，请稍后重试"
            return false
        }
        matrix = parseClassroomMatrix(root: root, filter: filters)
        queryID = UUID()
        loginExpired = false
        return true
    }

    private func parseClassroomMatrix(root: [Any], filter: ClassroomFilters) -> ClassroomMatrix {
        struct Period {
            let jcb1: String
            let jcb2: String
            let jcb3: String
            let kssj: String
            let jssj: String
        }

        var periods: [Period] = []
        if let rawPeriods = root[safe: 0] as? [Any] {
            for item in rawPeriods {
                guard let object = item as? [String: Any] else { continue }
                periods.append(Period(
                    jcb1: Parser.string(object["jcb1"]).trimmed,
                    jcb2: Parser.string(object["jcb2"]).trimmed,
                    jcb3: Parser.string(object["jcb3"]).trimmed,
                    kssj: Parser.string(object["kssj"]).trimmed,
                    jssj: Parser.string(object["jssj"]).trimmed
                ))
            }
        }
        let startXq = Parser.int(root[safe: 1])
        let endXq = Parser.int(root[safe: 2])
        let xqList = (root[safe: 3] as? [Any])?.map { Parser.string($0).trimmed } ?? []
        let xqjg = Parser.int(root[safe: 5])
        let argCount = (root[safe: 6] as? [Any])?.count ?? 0
        let roomRows = (root[safe: 4] as? [Any]) ?? []

        let selectedXq = Set(filter.selectXq.split(separator: ",").compactMap { Int(String($0).trimmed) })
        let selectedJc = Set(filter.selectJc.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty })

        var columns: [ClassroomColumn] = []
        let firstDay = (1...7).contains(startXq) ? startXq : 1
        let lastDay = (1...7).contains(endXq) ? endXq : 7
        if firstDay <= lastDay {
            for day in firstDay...lastDay {
                if filter.jyms == "0", !selectedXq.contains(day) { continue }
                for period in periods {
                    let tdvalue = period.jcb1 + period.jcb2 + period.jcb3
                    if !selectedJc.isEmpty, !selectedJc.contains(tdvalue) { continue }
                    let fallbackDay = classroomWeekdayLabels[day - 1]
                    let dayLabel: String
                    if day < xqList.count, !xqList[day].isEmpty {
                        dayLabel = xqList[day]
                    } else {
                        dayLabel = fallbackDay
                    }
                    let sectionLabel = [period.jcb1, period.jcb2, period.jcb3]
                        .filter { !$0.isEmpty }
                        .joined()
                    let timeRange = [period.kssj, period.jssj]
                        .filter { !$0.isEmpty }
                        .joined(separator: "-")
                    columns.append(ClassroomColumn(
                        id: "\(day)-\(tdvalue)",
                        dayLabel: dayLabel,
                        sectionLabel: sectionLabel,
                        tdvalue: tdvalue,
                        timeRange: timeRange
                    ))
                }
            }
        }

        var rooms: [ClassroomRoom] = []
        for (rowIndex, rawRow) in roomRows.enumerated() {
            guard let row = rawRow as? [Any] else { continue }
            let metaBase: Int
            if xqjg > 0, !periods.isEmpty, xqjg * periods.count + 3 < row.count {
                metaBase = xqjg * periods.count
            } else {
                metaBase = row.count - 4
            }
            guard metaBase >= 0, metaBase + 3 < row.count else { continue }
            let code = Parser.string(row[metaBase + 1]).trimmed
            let seats = Parser.string(row[metaBase + 2]).trimmed
            let roomType = Parser.string(row[metaBase + 3]).trimmed
            let name = Parser.string(row[safe: 0]).trimmed
            let cellLimit = min(columns.count, argCount > 0 ? argCount : columns.count, max(metaBase, 0))
            var cells: [[String]] = []
            if cellLimit > 0 {
                for index in 0..<cellLimit {
                    let html = Parser.string(row[safe: index + 1])
                    cells.append(parseClassroomCell(html))
                }
            }
            while cells.count < columns.count {
                cells.append([])
            }
            rooms.append(ClassroomRoom(
                id: "\(rowIndex)-\(code)",
                name: name.isEmpty ? "未命名教室" : name,
                roomCode: code,
                roomType: roomType,
                seats: seats,
                cells: cells
            ))
        }

        let notice: String? = rooms.isEmpty ? "当前筛选条件下暂无教室占用数据" : nil
        return ClassroomMatrix(columns: columns, rooms: rooms, notice: notice)
    }
}

private func parseClassroomFormOptions(_ root: [String: Any]) -> ClassroomFormOptions? {
    let terms = parseClassroomRawOptions(root["terms"], allowBlank: false, blankLabel: "")
    let modes = parseClassroomRawOptions(root["modes"], allowBlank: false, blankLabel: "")
    guard !terms.isEmpty, !modes.isEmpty else { return nil }

    var defaults = ClassroomFilters()
    defaults.xnxqh = Parser.string(root["xnxqh"]).trimmed
    defaults.jyms = Parser.string(root["jyms"]).trimmed
    defaults.kbjcmsid = Parser.string(root["kbjcmsid"]).trimmed
    defaults.xqbh = Parser.string(root["xqbh"]).trimmed
    defaults.jxqbh = Parser.string(root["jxqbh"]).trimmed
    defaults.jxlbh = Parser.string(root["jxlbh"]).trimmed
    defaults.jsbh = Parser.string(root["jsbh"]).trimmed
    defaults.jslx = Parser.string(root["jslx"]).trimmed
    defaults.bjfh = Parser.string(root["bjfh"]).trimmed
    defaults.yx = Parser.string(root["yx"]).trimmed
    defaults.selectZc = Parser.string(root["selectZc"]).trimmed
    defaults.selectXq = Parser.string(root["selectXq"]).trimmed
    defaults.selectJc = Parser.string(root["selectJc"]).trimmed

    if defaults.xnxqh.isEmpty { defaults.xnxqh = terms.first?.value ?? "" }
    if defaults.jyms.isEmpty { defaults.jyms = "0" }
    if defaults.kbjcmsid.isEmpty { defaults.kbjcmsid = modes.first?.value ?? "" }
    if defaults.bjfh.isEmpty { defaults.bjfh = "=" }
    if defaults.selectZc.isEmpty { defaults.selectZc = "1" }
    if defaults.selectXq.isEmpty { defaults.selectXq = "1,2,3,4,5,6,7" }
    if defaults.selectJc.isEmpty { defaults.selectJc = "0102,0304,0506,0708,0910,1112" }

    return ClassroomFormOptions(
        terms: terms,
        modes: modes,
        campuses: parseClassroomRawOptions(root["campuses"], allowBlank: true, blankLabel: "全部校区"),
        roomTypes: parseClassroomRawOptions(root["roomTypes"], allowBlank: true, blankLabel: "全部类型"),
        operators: parseClassroomRawOptions(root["operators"], allowBlank: false, blankLabel: ""),
        units: parseClassroomRawOptions(root["units"], allowBlank: true, blankLabel: "全部单位"),
        defaults: defaults
    )
}

private func parseClassroomRawOptions(_ value: Any?, allowBlank: Bool, blankLabel: String) -> [TermOption] {
    guard let items = value as? [Any] else { return [] }
    var seen = Set<String>()
    var result: [TermOption] = []
    for item in items {
        guard let object = item as? [String: Any] else { continue }
        let rawValue = Parser.string(object["v"]).trimmed
        let rawLabel = Parser.string(object["t"]).trimmed
        if rawValue.isEmpty {
            if allowBlank, !seen.contains("") {
                seen.insert("")
                result.append(TermOption(value: "", label: blankLabel))
            }
            continue
        }
        guard !seen.contains(rawValue) else { continue }
        seen.insert(rawValue)
        result.append(TermOption(value: rawValue, label: rawLabel.isEmpty ? rawValue : rawLabel))
    }
    return result
}

private func parseClassroomCell(_ html: String) -> [String] {
    if html.trimmed.isEmpty { return [] }
    let ns = html as NSString
    let fullRange = NSRange(location: 0, length: ns.length)
    let matches = classroomIconNameRegex.matches(in: html, range: fullRange)
    var kinds = Set<String>()
    var hasIconTag = false
    for match in matches {
        hasIconTag = true
        let name = ns.substring(with: match.range(at: 1))
        if let kind = classroomIconMap[name] {
            kinds.insert(kind)
        }
    }
    if html.contains("y-icon") {
        kinds.insert("grad")
    }
    let plain = classroomTagRegex.stringByReplacingMatches(
        in: html,
        range: fullRange,
        withTemplate: ""
    ).trimmed
    if kinds.isEmpty, hasIconTag || !plain.isEmpty {
        kinds.insert("other")
    }
    return kinds.sorted {
        (ClassroomKind.order.firstIndex(of: $0) ?? 99) < (ClassroomKind.order.firstIndex(of: $1) ?? 99)
    }
}
