import Foundation

extension AppModel {

    /// 新增或编辑课程；editingId 为空表示新增，否则覆盖对应 id 的课程。
    func saveCourse(_ course: Course, editingId: String?) {
        var saved = course
        if let editingId, !editingId.isEmpty {
            saved.id = editingId
            let added = localEdits[editingId]?.added ?? false
            localEdits[editingId] = LocalCourseEdit(course: saved, added: added, removed: false)
        } else {
            let id = "local|\(Int(Date().timeIntervalSince1970 * 1000))"
            saved.id = id
            localEdits[id] = LocalCourseEdit(course: saved, added: true, removed: false)
        }
        persistLocalEdits()
    }

    /// 删除课程：新增项直接移除，教务解析项标记为隐藏。
    func deleteCourse(_ course: Course) {
        if localEdits[course.id]?.added == true {
            localEdits.removeValue(forKey: course.id)
        } else {
            localEdits[course.id] = LocalCourseEdit(course: course, added: false, removed: true)
        }
        persistLocalEdits()
    }

    /// 清除全部本地课程编辑，恢复教务原始课表。
    func resetLocalCourses() {
        localEdits = [:]
        persistLocalEdits()
    }

    private func persistLocalEdits() {
        LocalCourseStore.save(localEdits)
        rebuildEffectiveCourses()
    }
}
