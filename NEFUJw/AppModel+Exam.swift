import Foundation

extension AppModel {

    /// 考试数据获取：触发页面自身查询后解析分页表格。
    /// 采集未完成且无行时自动重试一次；silent 失败时保留已有缓存与错误提示。
    func loadExams(
        term: String? = nil,
        category: String? = nil,
        silent: Bool = false,
        retryOnTimeout: Bool = true
    ) async {
        guard !examLoading else { return }
        guard await prepareRequest() else {
            if exam == nil {
                examError = loginMessage.isEmpty ? "请先登录教务系统" : loginMessage
            }
            return
        }
        guard !examLoading else { return }
        examLoading = true
        if !silent { examError = nil }
        examLoginExpired = false
        defer { examLoading = false }

        let fallbackTerm = homeTerm.isEmpty ? ttTerm : homeTerm
        let resolvedTerm: String
        if let term, !term.isEmpty {
            resolvedTerm = term
        } else if !examTerm.isEmpty {
            resolvedTerm = examTerm
        } else {
            resolvedTerm = fallbackTerm
        }
        let resolvedCategory = category ?? examCategory
        if !resolvedTerm.isEmpty { examTerm = resolvedTerm }
        examCategory = resolvedCategory

        let trigger = Scripts.examTrigger(term: resolvedTerm, category: resolvedCategory)
        let maxAttempts = retryOnTimeout ? 2 : 1
        var parsed: ExamData?
        var rawJSON: String?

        for _ in 0..<maxAttempts {
            let json = await session.harvest(
                url: WebSession.examURL,
                script: trigger,
                postScript: Scripts.examCollect,
                readyScript: Scripts.paginationReady,
                postDelay: 20,
                timeout: 28
            )
            guard let json, let data = Parser.exam(json) else { continue }
            parsed = data
            rawJSON = json
            if data.isLogin { break }
            if !data.complete, data.rows.isEmpty { continue }
            break
        }

        guard let data = parsed, let json = rawJSON else {
            if exam == nil || !silent {
                examError = "加载失败，请检查网络后重试"
            }
            return
        }
        if data.isLogin {
            loggedIn = false
            sessionExpired = true
            examLoginExpired = true
            if exam == nil { examError = "登录会话已失效，请重新登录" }
            return
        }
        if !data.error.isEmpty, data.rows.isEmpty {
            if !silent || exam == nil {
                examError = "考试数据获取失败：\(data.error)"
            }
            return
        }
        if !data.complete, data.rows.isEmpty {
            if exam == nil || !silent {
                examError = "考试安排采集未完成，请稍后重试"
            }
            return
        }
        // 采集不完整时保留原有完整缓存，不用残缺结果覆盖。
        if !data.complete, exam != nil {
            return
        }

        exam = data
        examFromCache = false
        if !data.selectedTerm.isEmpty { examTerm = data.selectedTerm }
        if !data.selectedCategory.isEmpty { examCategory = data.selectedCategory }
        if data.complete {
            DiskCache.saveString(json, key: CacheKey.exams)
        }
        examError = nil
        rebuildEffectiveCourses()
    }
}
