import Foundation

/// 本地缓存：课表/考试/成绩/课程成绩/培养方案以原始 JSON 字符串保存，
/// 优先展示缓存，后台刷新成功后覆盖。
enum DiskCache {
    private static let folderName = "NEFUJw"

    private static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func url(_ key: String) -> URL {
        dir.appendingPathComponent(key + ".json")
    }

    static func saveString(_ value: String, key: String) {
        saveData(Data(value.utf8), key: key)
    }

    static func loadString(key: String) -> String? {
        guard let data = loadData(key: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func saveData(_ data: Data, key: String) {
        try? data.write(to: url(key), options: .atomic)
    }

    static func loadData(key: String) -> Data? {
        try? Data(contentsOf: url(key))
    }

    static func remove(key: String) {
        try? FileManager.default.removeItem(at: url(key))
    }

    /// 只清业务缓存，不动账号与设置。
    static func removeAll() {
        for key in ["timetable", "exams", "grades", "course_scores", "training_plan"] {
            remove(key: key)
        }
    }
}

/// 本地课程覆盖存储：记录用户对单节课的编辑和自行新增的课程。
/// 仅作用于展示层，与教务课表缓存分开持久化。
enum LocalCourseStore {
    private static let key = "local_courses"

    static func load() -> [String: LocalCourseEdit] {
        guard let data = DiskCache.loadData(key: key),
              let edits = try? JSONDecoder().decode([String: LocalCourseEdit].self, from: data) else {
            return [:]
        }
        return edits
    }

    static func save(_ edits: [String: LocalCourseEdit]) {
        guard let data = try? JSONEncoder().encode(edits) else { return }
        DiskCache.saveData(data, key: key)
    }
}
