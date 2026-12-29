import Foundation

extension AppModel {

    // MARK: 课程成绩查询（cjcx_frm）

    /// silent=true 时失败不清空已有数据。
    func loadCourseScores(filters: CourseScoreFilters, silent: Bool = false) async {
        guard !courseScoreLoading else { return }
        guard await prepareRequest() else {
            if courseScore == nil {
                courseScoreError = loginMessage.isEmpty ? "请先登录教务系统" : loginMessage
            }
            return
        }
        guard !courseScoreLoading else { return }
        courseScoreLoading = true
        if !silent { courseScoreError = nil }
        courseScoreLoginExpired = false
        defer { courseScoreLoading = false }

        guard let json = await session.harvest(
            url: WebSession.courseScoreURL,
            script: Scripts.courseScoreTrigger(filters: filters),
            postScript: Scripts.courseScoreList,
            readyScript: Scripts.paginationReady,
            postDelay: 20,
            timeout: 28
        ), let data = Parser.courseScore(json) else {
            if courseScore == nil || !silent {
                courseScoreError = "加载失败，请检查网络后重试"
            }
            return
        }
        if data.isLogin {
            loggedIn = false
            sessionExpired = true
            courseScoreLoginExpired = true
            if courseScore == nil { courseScoreError = "登录会话已失效，请重新登录" }
            return
        }
        if !data.error.isEmpty, data.rows.isEmpty {
            if courseScore == nil || !silent {
                courseScoreError = data.error
            }
            return
        }
        if !data.complete, data.rows.isEmpty {
            if courseScore == nil || !silent {
                courseScoreError = "课程成绩采集未完成，请稍后重试"
            }
            return
        }
        if !data.complete, courseScore != nil {
            return
        }
        courseScore = data
        courseScoreFromCache = false
        courseScoreError = nil
        if data.complete, filters == CourseScoreFilters() {
            DiskCache.saveString(json, key: CacheKey.courseScores)
        }
    }

    /// 按筛选条件重新查询课程成绩。
    func applyCourseScoreFilters(_ filters: CourseScoreFilters) async {
        courseScoreFilters = filters
        await loadCourseScores(filters: filters, silent: false)
    }

    // MARK: 培养方案查询（pyfa_query）

    func loadTrainingPlan(filters: TrainingPlanFilters, silent: Bool = false) async {
        guard !trainingPlanLoading else { return }
        guard await prepareRequest() else {
            if trainingPlan == nil {
                trainingPlanError = loginMessage.isEmpty ? "请先登录教务系统" : loginMessage
            }
            return
        }
        guard !trainingPlanLoading else { return }
        trainingPlanLoading = true
        if !silent { trainingPlanError = nil }
        trainingPlanLoginExpired = false
        defer { trainingPlanLoading = false }

        guard let json = await session.harvest(
            url: WebSession.trainingPlanURL,
            script: Scripts.trainingPlanTrigger(filters: filters),
            postScript: Scripts.trainingPlanCollect,
            readyScript: Scripts.paginationReady,
            postDelay: 20,
            timeout: 28
        ), let data = Parser.trainingPlan(json) else {
            if trainingPlan == nil || !silent {
                trainingPlanError = "加载失败，请检查网络后重试"
            }
            return
        }
        if data.isLogin {
            loggedIn = false
            sessionExpired = true
            trainingPlanLoginExpired = true
            if trainingPlan == nil { trainingPlanError = "登录会话已失效，请重新登录" }
            return
        }
        if !data.error.isEmpty, data.rows.isEmpty {
            if trainingPlan == nil || !silent {
                trainingPlanError = data.error
            }
            return
        }
        if !data.complete, data.rows.isEmpty {
            if trainingPlan == nil || !silent {
                trainingPlanError = "培养方案采集未完成，请稍后重试"
            }
            return
        }
        if !data.complete, trainingPlan != nil {
            return
        }
        trainingPlan = data
        trainingPlanFromCache = false
        trainingPlanError = nil
        if data.complete, filters == TrainingPlanFilters() {
            DiskCache.saveString(json, key: CacheKey.trainingPlan)
        }
    }

    func applyTrainingPlanFilters(_ filters: TrainingPlanFilters) async {
        trainingPlanFilters = filters
        await loadTrainingPlan(filters: filters, silent: false)
    }
}
