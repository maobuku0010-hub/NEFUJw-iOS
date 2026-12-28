import Foundation

extension AppModel {

    // MARK: 课表加载

    func loadTimetable(term: String? = nil, campus: String? = nil) async {
        guard !timetableLoading else { return }
        guard await prepareRequest() else {
            if timetable == nil {
                timetableError = loginMessage.isEmpty ? "请先登录教务系统" : loginMessage
            }
            return
        }
        guard !timetableLoading else { return }
        timetableLoading = true
        timetableError = nil
        defer { timetableLoading = false }

        let previousTerm = ttTerm
        if let term { ttTerm = term }
        if let campus { ttCampus = campus }

        // 先读主页周次，推算当前学期首周周一作为日期锚点。
        await refreshWeekAnchor()

        let url = WebSession.timetableURL(
            term: ttTerm.isEmpty ? nil : ttTerm,
            campus: ttCampus.isEmpty ? nil : ttCampus
        )
        guard let json = await session.harvest(url: url, script: Scripts.timetable) else {
            timetableError = "加载失败，请检查网络后重试"
            return
        }
        guard let data = Parser.timetable(json) else {
            timetableError = "课表解析失败，教务页面结构可能已改版"
            return
        }
        if data.isLogin {
            loggedIn = false
            sessionExpired = true
            timetableError = "登录会话已失效，请重新登录"
            return
        }

        timetable = data
        timetableFromCache = false
        ttTerm = data.selectedTerm
        ttCampus = data.selectedCampus
        maxWeek = data.maxWeek
        // 所选学期按惯例固定首周周一；无法解析时回退主页周次推算的锚点。
        let anchor = DateUtil.anchor(forTerm: data.selectedTerm) ?? currentTermAnchor
        weekAnchor = anchor
        let isCurrentTerm = homeTerm.isEmpty || data.selectedTerm == homeTerm
        if isCurrentTerm, let currentTermAnchor {
            realWeek = DateUtil.realWeek(anchor: currentTermAnchor)
            currentWeek = min(max(realWeek, 1), maxWeek)
        } else if previousTerm != data.selectedTerm {
            currentWeek = 1
        } else {
            currentWeek = min(max(currentWeek, 1), maxWeek)
        }
        timetableError = nil
        DiskCache.saveString(json, key: CacheKey.timetable)
        rebuildEffectiveCourses()
    }

    /// 从主页“第N周”推算当前学期首周周一，结果持久化以便离线使用。
    private func refreshWeekAnchor() async {
        guard let json = await session.harvest(url: WebSession.homeURL, script: Scripts.week),
              let check = Parser.week(json), (1...30).contains(check.week) else { return }
        let thisMonday = DateUtil.monday(of: Date())
        let anchor = DateUtil.addDays(-(check.week - 1) * 7, to: thisMonday)
        currentTermAnchor = anchor
        defaults.set(anchor, forKey: SettingsKey.termAnchor)
        realWeek = DateUtil.realWeek(anchor: anchor)
    }

    // MARK: 周次与日期

    func selectWeek(_ week: Int) {
        currentWeek = min(max(week, 1), max(maxWeek, 1))
    }

    func goToCurrentWeek() {
        currentWeek = min(max(realWeek, 1), max(maxWeek, 1))
    }

    func inWeek(_ course: Course, week: Int) -> Bool {
        course.weekStart == 0 || (week >= course.weekStart && week <= course.weekEnd)
    }

    /// 第 week 周周一到周日对应的日期。
    func dates(forWeek week: Int) -> [Date] {
        if let anchor = weekAnchor ?? currentTermAnchor {
            return (1...7).map { DateUtil.date(anchor: anchor, week: week, day: $0) }
        }
        let thisMonday = DateUtil.monday(of: Date())
        let delta = (week - max(realWeek, 1)) * 7
        return (0..<7).map { DateUtil.addDays(delta + $0, to: thisMonday) }
    }

    // MARK: 展示层课程合并

    /// 应用本地覆盖、隐藏与新增，再叠加考试安排，生成展示用课程列表。
    func rebuildEffectiveCourses() {
        var merged: [Course] = []
        for base in timetable?.courses ?? [] {
            if let edit = localEdits[base.id] {
                if !edit.removed { merged.append(edit.course) }
            } else {
                merged.append(base)
            }
        }
        let added = localEdits.values
            .filter { $0.added && !$0.removed }
            .map { $0.course }
            .sorted { ($0.day, $0.displaySectionStart, $0.name) < ($1.day, $1.displaySectionStart, $1.name) }
        merged.append(contentsOf: added)
        if examsInTimetable {
            merged.append(contentsOf: examCourses())
        }
        effectiveCourses = merged
    }

    /// 将考试安排按日期与节次映射到课表；仅叠加当前课表学期，无法解析时间的条目跳过。
    private func examCourses() -> [Course] {
        guard let data = exam else { return [] }
        if !data.selectedTerm.isEmpty, !ttTerm.isEmpty, data.selectedTerm != ttTerm {
            return []
        }
        let headers = data.headers
        func cell(_ row: [String], _ name: String) -> String {
            guard let index = headers.firstIndex(where: { $0.contains(name) }) else { return "" }
            return row[safe: index] ?? ""
        }
        return data.rows.enumerated().compactMap { index, row in
            let name = cell(row, "课程名称")
            guard !name.isEmpty else { return nil }
            let timeText = cell(row, "考试时间")
            guard let date = CalendarHelper.parseExamDate(timeText),
                  let sections = CalendarHelper.parseExamSections(cell(row, "考试节次")) else {
                return nil
            }
            let weekday = Calendar.current.component(.weekday, from: date)
            let day = weekday == 1 ? 7 : weekday - 1
            let week = DateUtil.week(of: date, anchor: weekAnchor ?? currentTermAnchor)
            return Course(
                id: "exam|\(name)|\(Int(date.timeIntervalSince1970))|\(sections.start)|\(index)",
                name: "\(name)（考试）",
                slot: max(sections.start - 1, 0),
                day: day,
                weeksText: timeText,
                weekStart: week,
                weekEnd: week,
                sectionStart: sections.start,
                sectionEnd: sections.end,
                teacher: cell(row, "授课教师"),
                room: cell(row, "考场"),
                code: cell(row, "课程编号"),
                extra: "考试安排"
            )
        }
    }

    // MARK: 课表导出

    /// 通过教务页面自身下载导出课表（xls），返回临时文件地址。
    func exportTimetable() async -> URL? {
        guard !timetableExporting else { return nil }
        guard let raw = timetable?.exportUrl, !raw.isEmpty else {
            timetableError = "当前页面没有导出链接，请刷新课表后重试"
            return nil
        }
        timetableExporting = true
        defer { timetableExporting = false }
        let url: URL
        if raw.hasPrefix("http") {
            url = URL(string: raw) ?? WebSession.homeURL
        } else {
            url = WebSession.url(path: raw)
        }
        guard let data = await session.download(url: url) else {
            timetableError = "课表导出失败，请检查网络或重新登录"
            return nil
        }
        let name = "NEFU课表_\(ttTerm.isEmpty ? "导出" : ttTerm).xls"
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            timetableError = "导出文件保存失败"
            return nil
        }
    }
}
