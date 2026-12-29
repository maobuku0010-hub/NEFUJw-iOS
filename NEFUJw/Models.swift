import Foundation

// MARK: - 基础模型

/// 下拉选项（学期 / 校区 / 考试类别 / 课程性质等）。
struct TermOption: Identifiable, Hashable {
    let value: String
    let label: String
    var id: String { value }
}

/// 单条课程记录。id 为展示层稳定标识，本地编辑用它定位对应课程。
struct Course: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var slot: Int          // 大节行索引（0 起）
    var day: Int           // 1=周一 … 7=周日
    var weeksText: String  // 原始时间文本，如 "6-11周[1-2节]"
    var weekStart: Int     // 起始周（0 表示未知）
    var weekEnd: Int
    var sectionStart: Int  // 起始小节（0 表示未知）
    var sectionEnd: Int
    var teacher: String
    var room: String
    var code: String
    var extra: String

    var isExam: Bool { id.hasPrefix("exam|") }
    var isLocal: Bool { id.hasPrefix("local|") }
    var isParsed: Bool { !isExam && !isLocal }

    /// 展示用节次：解析不到小节时退回到大节行。
    var displaySectionStart: Int {
        if sectionStart > 0 { return sectionStart }
        return min(max(slot + 1, 1), 12)
    }

    var displaySectionEnd: Int {
        let start = displaySectionStart
        if sectionEnd >= start { return min(sectionEnd, 12) }
        if sectionEnd > 0 { return max(sectionEnd, start) }
        return min(start + 1, 12)
    }

    static func stableId(
        name: String, day: Int, slot: Int,
        weekStart: Int, weekEnd: Int,
        sectionStart: Int, sectionEnd: Int,
        code: String, weeksText: String
    ) -> String {
        let parts: [String] = [
            "jw", name, String(day), String(slot),
            String(weekStart), String(weekEnd),
            String(sectionStart), String(sectionEnd),
            code, weeksText
        ]
        return parts.joined(separator: "|")
    }
}

/// 课表页解析结果。
struct TimetableData {
    var terms: [TermOption] = []
    var selectedTerm: String = ""
    var campuses: [TermOption] = []
    var selectedCampus: String = ""
    var maxWeek: Int = 25
    var slots: [String] = []
    var slotSections: [String] = []
    var courses: [Course] = []
    var exportUrl: String = ""
    var isLogin: Bool = false
}

/// 考试安排页解析结果。
struct ExamData {
    var terms: [TermOption] = []
    var selectedTerm: String = ""
    var categories: [TermOption] = []
    var selectedCategory: String = ""
    var headers: [String] = []
    var rows: [[String]] = []
    var error: String = ""
    var diag: String = ""
    var isLogin: Bool = false
    var complete: Bool = true
}

/// 个人成绩查询页解析结果。
struct GradeData {
    var terms: [TermOption] = []
    var selectedTerm: String = ""
    var kinds: [TermOption] = []
    var selectedKind: String = ""
    var headers: [String] = []
    var rows: [[String]] = []
    var complete: Bool = true
    var isLogin: Bool = false
    /// 与 rows 一一对应的成绩详情 id（cj0703id）。
    var detailIds: [String] = []
}

/// 成绩详情页解析结果。
struct GradeDetail {
    var items: [String] = []
    var total: String = ""
    var note: String = ""
    var ok: Bool = false
}

/// 课程成绩查询（cjcx_frm）筛选条件。
struct CourseScoreFilters: Equatable {
    var zytype: String = "0"
    var kksj: String = ""
    var kcxz: String = ""
    var kcsx: String = ""
    var kcmc: String = ""
    var xsfs: String = "all"
}

struct CourseScoreStat {
    var value: String = ""
    var rank: String = ""
}

struct CourseScoreStats {
    var pjxfjd = CourseScoreStat()
    var jqpjf = CourseScoreStat()
    var bxjqpjf = CourseScoreStat()
    var sspjf = CourseScoreStat()
}

struct CourseScoreRef: Hashable {
    var xs0101id: String = ""
    var jx0404id: String = ""
    var cj0708id: String = ""
    var zcj: String = ""
}

/// 课程成绩查询页（cjcx_frm）解析结果。
struct CourseScoreData {
    var zytypes: [TermOption] = []
    var terms: [TermOption] = []
    var kcxzs: [TermOption] = []
    var kcsxs: [TermOption] = []
    var xsfs: [TermOption] = []
    var headers: [String] = []
    var rows: [[String]] = []
    var refs: [CourseScoreRef] = []
    var stats = CourseScoreStats()
    var error: String = ""
    var isLogin: Bool = false
    var complete: Bool = true
}

/// 培养方案查询（pyfa_query）筛选条件。
struct TrainingPlanFilters: Equatable {
    var kkxq: String = ""
    var kcxx: String = ""
}

/// 培养方案页解析结果。
struct TrainingPlanData {
    var terms: [TermOption] = []
    var headers: [String] = []
    var rows: [[String]] = []
    var totalCredits: Double = 0
    var totalHours: Int = 0
    var error: String = ""
    var isLogin: Bool = false
    var complete: Bool = true
}

/// 登录状态检测。
struct LoginCheck {
    var ok: Bool = false
    var title: String = ""
    var term: String = ""
}

/// 主页周次检测。
struct WeekCheck {
    var week: Int = 0
    var title: String = ""
}

/// 本地课程覆盖：added 表示本机新增，removed 表示隐藏解析出的课程。
struct LocalCourseEdit: Codable {
    var course: Course
    var added: Bool
    var removed: Bool
}

// MARK: - JSON 解析辅助

enum Parser {
    static func object(_ json: String?) -> [String: Any]? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func dataObject(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func string(_ value: Any?) -> String {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return ""
    }

    static func int(_ value: Any?) -> Int {
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value.trimmingCharacters(in: .whitespaces)) ?? 0 }
        return 0
    }

    static func double(_ value: Any?) -> Double {
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String {
            return Double(value.trimmingCharacters(in: .whitespaces)) ?? 0
        }
        return 0
    }

    static func bool(_ value: Any?, default fallback: Bool = false) -> Bool {
        if let value = value as? NSNumber { return value.boolValue }
        if let value = value as? String { return ["true", "1", "yes"].contains(value.lowercased()) }
        return fallback
    }

    /// 解析 [{v,t}] 下拉选项，忽略空值项。
    static func options(_ root: [String: Any], key: String) -> [TermOption] {
        guard let array = root[key] as? [[String: Any]] else { return [] }
        return array.compactMap { item in
            let value = string(item["v"])
            guard !value.isEmpty else { return nil }
            return TermOption(value: value, label: string(item["t"]))
        }
    }

    static func headers(_ root: [String: Any]) -> [String] {
        (root["headers"] as? [Any])?.map { string($0) } ?? []
    }

    static func rows(_ root: [String: Any]) -> [[String]] {
        guard let array = root["rows"] as? [Any] else { return [] }
        return array.compactMap { item in
            guard let row = item as? [Any] else { return nil }
            return row.map { string($0) }
        }
    }

    // MARK: 各页面数据

    static func timetable(_ json: String) -> TimetableData? {
        guard let root = object(json) else { return nil }
        let rawCourses = root["courses"] as? [[String: Any]] ?? []
        let courses: [Course] = rawCourses.compactMap { item in
            let name = string(item["name"])
            guard !name.isEmpty else { return nil }
            let day = int(item["day"])
            let slot = int(item["slot"])
            let weekStart = int(item["weekStart"])
            let weekEnd = int(item["weekEnd"])
            let sectionStart = int(item["sectionStart"])
            let sectionEnd = int(item["sectionEnd"])
            let code = string(item["code"])
            let weeksText = string(item["weeksText"])
            let id = string(item["id"]).isEmpty
                ? Course.stableId(
                    name: name, day: day, slot: slot,
                    weekStart: weekStart, weekEnd: weekEnd,
                    sectionStart: sectionStart, sectionEnd: sectionEnd,
                    code: code, weeksText: weeksText
                )
                : string(item["id"])
            return Course(
                id: id, name: name, slot: slot, day: day,
                weeksText: weeksText, weekStart: weekStart, weekEnd: weekEnd,
                sectionStart: sectionStart, sectionEnd: sectionEnd,
                teacher: string(item["teacher"]), room: string(item["room"]),
                code: code, extra: string(item["extra"])
            )
        }
        let rawMaxWeek = int(root["maxWeek"])
        let maxWeek = rawMaxWeek > 0 ? min(rawMaxWeek, 60) : 25
        return TimetableData(
            terms: options(root, key: "terms"),
            selectedTerm: string(root["selectedTerm"]),
            campuses: options(root, key: "campuses"),
            selectedCampus: string(root["selectedCampus"]),
            maxWeek: maxWeek,
            slots: (root["slots"] as? [Any])?.map { string($0) } ?? [],
            slotSections: (root["slotSections"] as? [Any])?.map { string($0) } ?? [],
            courses: courses,
            exportUrl: string(root["exportUrl"]),
            isLogin: bool(root["isLogin"])
        )
    }

    static func exam(_ json: String) -> ExamData? {
        guard let root = object(json) else { return nil }
        return ExamData(
            terms: options(root, key: "terms"),
            selectedTerm: string(root["selectedTerm"]),
            categories: options(root, key: "categories"),
            selectedCategory: string(root["selectedCategory"]),
            headers: headers(root),
            rows: rows(root),
            error: string(root["error"]),
            diag: string(root["diag"]),
            isLogin: bool(root["isLogin"]),
            complete: bool(root["complete"], default: true)
        )
    }

    static func grades(_ json: String) -> GradeData? {
        guard let root = object(json) else { return nil }
        let items = root["items"] as? [[String: Any]] ?? []
        let keys = ["qxmc", "kch", "kcmc", "xf", "zxs", "khfs", "kcsx"]
        let gradeRows = items.map { item -> [String] in keys.map { string(item[$0]) } }
        let ids = items.map { string($0["id"]) }
        return GradeData(
            terms: options(root, key: "terms"),
            selectedTerm: string(root["selectedTerm"]),
            kinds: options(root, key: "kinds"),
            selectedKind: string(root["selectedKind"]),
            headers: ["开课学期", "课程号", "课程名称", "学分", "总学时", "考核方式", "课程属性"],
            rows: gradeRows,
            complete: bool(root["complete"], default: true),
            isLogin: bool(root["isLogin"]),
            detailIds: ids
        )
    }

    static func gradeDetail(_ json: String) -> GradeDetail? {
        guard let root = object(json) else { return nil }
        return GradeDetail(
            items: (root["items"] as? [Any])?.map { string($0) } ?? [],
            total: string(root["total"]),
            note: string(root["note"]),
            ok: bool(root["ok"])
        )
    }

    static func courseScore(_ json: String) -> CourseScoreData? {
        guard let root = object(json) else { return nil }
        let refs: [CourseScoreRef] = (root["refs"] as? [[String: Any]] ?? []).map { item in
            CourseScoreRef(
                xs0101id: string(item["xs0101id"]),
                jx0404id: string(item["jx0404id"]),
                cj0708id: string(item["cj0708id"]),
                zcj: string(item["zcj"])
            )
        }
        let statsRoot = root["stats"] as? [String: Any] ?? [:]
        let stats = CourseScoreStats(
            pjxfjd: CourseScoreStat(value: string(statsRoot["pjxfjd"])),
            jqpjf: CourseScoreStat(
                value: string(statsRoot["jqpjf"]),
                rank: string(statsRoot["jqpjfpm"])
            ),
            bxjqpjf: CourseScoreStat(
                value: string(statsRoot["bxjqpjf"]),
                rank: string(statsRoot["bxjqpjfpm"])
            ),
            sspjf: CourseScoreStat(value: string(statsRoot["sspjf"]))
        )
        return CourseScoreData(
            zytypes: options(root, key: "zytypes"),
            terms: options(root, key: "terms"),
            kcxzs: options(root, key: "kcxzs"),
            kcsxs: options(root, key: "kcsxs"),
            xsfs: options(root, key: "xsfs"),
            headers: headers(root),
            rows: rows(root),
            refs: refs,
            stats: stats,
            error: string(root["error"]),
            isLogin: bool(root["isLogin"]),
            complete: bool(root["complete"], default: true)
        )
    }

    static func trainingPlan(_ json: String) -> TrainingPlanData? {
        guard let root = object(json) else { return nil }
        return TrainingPlanData(
            terms: options(root, key: "terms"),
            headers: headers(root),
            rows: rows(root),
            totalCredits: double(root["totalCredits"]),
            totalHours: int(root["totalHours"]),
            error: string(root["error"]),
            isLogin: bool(root["isLogin"]),
            complete: bool(root["complete"], default: true)
        )
    }

    static func loginCheck(_ json: String) -> LoginCheck? {
        guard let root = object(json) else { return nil }
        return LoginCheck(
            ok: bool(root["ok"]),
            title: string(root["title"]),
            term: string(root["term"])
        )
    }

    static func week(_ json: String) -> WeekCheck? {
        guard let root = object(json) else { return nil }
        return WeekCheck(week: int(root["week"]), title: string(root["title"]))
    }
}

// MARK: - 通用小工具

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension Array where Element == TermOption {
    /// 补充“全部”选项：教务页面常用空值表示不限，但下拉解析会丢弃空值。
    func withAll(_ title: String = "全部") -> [TermOption] {
        if contains(where: { $0.value.isEmpty }) { return self }
        return [TermOption(value: "", label: title)] + self
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
