import Foundation

extension AppModel {

    /// 抓取分页成绩列表与详情 id；silent 失败时保留已有缓存。
    func loadGrades(term: String? = nil, kind: String? = nil, silent: Bool = false) async {
        guard !gradeLoading else { return }
        guard await prepareRequest() else {
            if grade == nil {
                gradeError = loginMessage.isEmpty ? "请先登录教务系统" : loginMessage
            }
            return
        }
        guard !gradeLoading else { return }
        gradeLoading = true
        if !silent { gradeError = nil }
        gradeLoginExpired = false
        defer { gradeLoading = false }

        let fallbackTerm = homeTerm.isEmpty ? ttTerm : homeTerm
        let resolvedTerm: String
        if let term, !term.isEmpty {
            resolvedTerm = term
        } else if !gradeTerm.isEmpty {
            resolvedTerm = gradeTerm
        } else {
            resolvedTerm = fallbackTerm
        }
        let resolvedKind = kind ?? gradeKind
        if !resolvedTerm.isEmpty { gradeTerm = resolvedTerm }
        gradeKind = resolvedKind

        let trigger = Scripts.gradeTrigger(term: resolvedTerm, kind: resolvedKind)
        var parsed: GradeData?
        var rawJSON: String?

        for _ in 0..<2 {
            let json = await session.harvest(
                url: WebSession.gradeURL,
                script: trigger,
                postScript: Scripts.gradeList,
                readyScript: Scripts.paginationReady,
                postDelay: 20,
                timeout: 28
            )
            guard let json, let data = Parser.grades(json) else { continue }
            parsed = data
            rawJSON = json
            if data.isLogin { break }
            if !data.complete, data.rows.isEmpty { continue }
            break
        }

        guard let data = parsed, let json = rawJSON else {
            if grade == nil || !silent {
                gradeError = "加载失败，请检查网络后重试"
            }
            return
        }
        if data.isLogin {
            loggedIn = false
            sessionExpired = true
            gradeLoginExpired = true
            if grade == nil { gradeError = "登录会话已失效，请重新登录" }
            return
        }
        if !data.complete, data.rows.isEmpty {
            if grade == nil || !silent {
                gradeError = "成绩采集未完成，请稍后重试"
            }
            return
        }
        // 采集不完整时保留原有完整缓存。
        if !data.complete, grade != nil {
            return
        }

        grade = data
        gradeFromCache = false
        if !data.selectedTerm.isEmpty { gradeTerm = data.selectedTerm }
        if !data.selectedKind.isEmpty { gradeKind = data.selectedKind }
        if data.complete {
            DiskCache.saveString(json, key: CacheKey.grades)
        }
        gradeError = nil
    }

    /// 抓取单门课程的分项成绩详情。
    func fetchGradeDetail(id: String) async -> GradeDetail? {
        guard let json = await session.harvest(
            url: WebSession.gradeDetailURL(id: id),
            script: "({ready:true})",
            postScript: Scripts.gradeScores,
            readyScript: Scripts.scoreReady,
            postDelay: 3.5,
            timeout: 18
        ) else { return nil }
        return Parser.gradeDetail(json)
    }
}
