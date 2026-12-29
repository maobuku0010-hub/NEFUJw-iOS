import Combine
import Foundation
import SwiftUI

enum SettingsKey {
    static let autoLogin = "settings.autoLogin"
    static let theme = "settings.theme"
    static let examsInTimetable = "settings.examsInTimetable"
    static let developerMode = "settings.developerMode"
    static let disclaimer = "settings.disclaimerAgreed"
    static let lastAccount = "settings.lastAccount"
    static let termAnchor = "settings.currentTermAnchor"
    static let grabberEnabled = "settings.grabberEnabled"
    static let grabberConfig = "settings.grabberConfig"
    static let webEntry = "settings.webEntry"
}

enum CacheKey {
    static let timetable = "timetable"
    static let exams = "exams"
    static let grades = "grades"
    static let courseScores = "course_scores"
    static let trainingPlan = "training_plan"
}

/// 应用状态：登录、课表、考试、成绩、课程成绩、培养方案、设置与本地课程编辑。
@MainActor
final class AppModel: ObservableObject {

    // MARK: 登录

    @Published var loggedIn: Bool?
    @Published var term = ""
    @Published var homeTerm = ""
    @Published var loginMessage = ""
    @Published var loginBusy = false
    @Published var sessionExpired = false

    // MARK: 设置与账号

    @Published var accounts: [SavedAccount] = []
    @Published var currentAccount = ""
    @Published var autoLoginEnabled = true
    @Published var themeKey = AppTheme.defaultKey
    @Published var examsInTimetable = false
    @Published var developerMode = false
    @Published var disclaimerAgreed = false
    @Published var grabberEnabled = false
    @Published var grabberConfig = GrabberConfig()
    @Published var webEntryMode: WebEntryMode = .auto
    @Published var resolvedWebEntry: WebEntryMode?
    @Published var webEntryBusy = false

    // MARK: 课表

    @Published var timetable: TimetableData?
    @Published var timetableLoading = false
    @Published var timetableError: String?
    @Published var timetableFromCache = false
    @Published var ttTerm = ""
    @Published var ttCampus = ""
    @Published var currentWeek = 1
    @Published var realWeek = 1
    @Published var maxWeek = 25
    @Published var weekAnchor: Date?
    @Published var effectiveCourses: [Course] = []
    @Published var timetableExporting = false

    // MARK: 考试

    @Published var exam: ExamData?
    @Published var examLoading = false
    @Published var examError: String?
    @Published var examFromCache = false
    @Published var examLoginExpired = false
    @Published var examTerm = ""
    @Published var examCategory = ""

    // MARK: 个人成绩

    @Published var grade: GradeData?
    @Published var gradeLoading = false
    @Published var gradeError: String?
    @Published var gradeFromCache = false
    @Published var gradeLoginExpired = false
    @Published var gradeTerm = ""
    @Published var gradeKind = ""

    // MARK: 课程成绩

    @Published var courseScore: CourseScoreData?
    @Published var courseScoreLoading = false
    @Published var courseScoreError: String?
    @Published var courseScoreFromCache = false
    @Published var courseScoreLoginExpired = false
    @Published var courseScoreFilters = CourseScoreFilters()

    // MARK: 培养方案

    @Published var trainingPlan: TrainingPlanData?
    @Published var trainingPlanLoading = false
    @Published var trainingPlanError: String?
    @Published var trainingPlanFromCache = false
    @Published var trainingPlanLoginExpired = false
    @Published var trainingPlanFilters = TrainingPlanFilters()

    // MARK: 内部状态

    let session = WebSession()
    let defaults = UserDefaults.standard
    var localEdits: [String: LocalCourseEdit] = [:]
    var currentTermAnchor: Date?
    var autoRefreshDone: Set<String> = []
    var isAuthenticating = false
    var startupCompleted = false
    private var webEntryResolved = false
    private var webEntryResolving = false
    /// 当前打开的学生选课中心网页控制器，用于关闭总开关时立即停止任务。
    weak var activeGrabberController: WebController?

    init() {
        let savedWebEntry = WebEntryMode(rawValue: defaults.string(forKey: SettingsKey.webEntry) ?? "") ?? .auto
        webEntryMode = savedWebEntry
        switch savedWebEntry {
        case .webvpn:
            WebSession.useWebVPN()
            resolvedWebEntry = .webvpn
            webEntryResolved = true
        case .direct:
            WebSession.useDirect()
            resolvedWebEntry = .direct
            webEntryResolved = true
        case .auto:
            WebSession.useDirect()
            resolvedWebEntry = nil
            webEntryResolved = false
        }

        autoLoginEnabled = defaults.object(forKey: SettingsKey.autoLogin) as? Bool ?? true
        themeKey = defaults.string(forKey: SettingsKey.theme) ?? AppTheme.defaultKey
        examsInTimetable = defaults.bool(forKey: SettingsKey.examsInTimetable)
        developerMode = defaults.bool(forKey: SettingsKey.developerMode)
        disclaimerAgreed = defaults.bool(forKey: SettingsKey.disclaimer)
        grabberEnabled = defaults.bool(forKey: SettingsKey.grabberEnabled)
        if let data = defaults.data(forKey: SettingsKey.grabberConfig),
           let saved = try? JSONDecoder().decode(GrabberConfig.self, from: data) {
            grabberConfig = saved.normalized()
        }

        accounts = KeychainStore.loadAccounts()
        let last = defaults.string(forKey: SettingsKey.lastAccount) ?? ""
        if accounts.contains(where: { $0.account == last }) {
            currentAccount = last
        } else {
            currentAccount = accounts.sorted { $0.updatedAt > $1.updatedAt }.first?.account ?? ""
        }

        if let anchor = defaults.object(forKey: SettingsKey.termAnchor) as? Date {
            currentTermAnchor = anchor
        }
        realWeek = DateUtil.realWeek(anchor: currentTermAnchor)
        currentWeek = min(max(realWeek, 1), 25)
        localEdits = LocalCourseStore.load()
        restoreCaches()
        rebuildEffectiveCourses()
        GrabberNotifier.shared.activate()
    }

    // MARK: 教务入口

    var activeWebEntryTitle: String {
        if let resolvedWebEntry { return resolvedWebEntry.title }
        return "检测中…"
    }

    var isWebVPNActive: Bool {
        if let resolvedWebEntry { return resolvedWebEntry == .webvpn }
        return webEntryMode == .webvpn
    }

    private var webVPNLoginMessage: String {
        let prefix = webEntryMode == .auto && resolvedWebEntry == .webvpn ? "直连暂不可用，已切换到 WebVPN。" : ""
        return prefix + "WebVPN 需要统一身份认证（含验证码）：请到 设置 → 应用内登录 完成登录，返回后点“检测登录状态”。"
    }

    /// 解析当前教务入口。自动模式会探测直连，失败时改用 WebVPN。
    private func resolveWebEntryIfNeeded(force: Bool = false) async {
        if !force && webEntryResolved { return }
        if webEntryResolving {
            while webEntryResolving {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
            }
            return
        }
        webEntryResolving = true
        webEntryBusy = true
        defer {
            webEntryResolving = false
            webEntryBusy = false
        }
        switch webEntryMode {
        case .direct:
            WebSession.useDirect()
            resolvedWebEntry = .direct
        case .webvpn:
            WebSession.useWebVPN()
            resolvedWebEntry = .webvpn
        case .auto:
            if await WebSession.probeDirect() {
                WebSession.useDirect()
                resolvedWebEntry = .direct
            } else {
                WebSession.useWebVPN()
                resolvedWebEntry = .webvpn
            }
        }
        webEntryResolved = true
    }

    /// 设置页切换教务入口。
    func setWebEntry(_ mode: WebEntryMode) async {
        guard webEntryMode != mode else { return }
        while isAuthenticating || webEntryBusy {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
        }
        webEntryMode = mode
        defaults.set(mode.rawValue, forKey: SettingsKey.webEntry)
        webEntryResolved = false
        resolvedWebEntry = nil
        loggedIn = nil
        sessionExpired = false
        loginMessage = ""
        await resolveWebEntryIfNeeded(force: true)
        if disclaimerAgreed {
            await recheckLogin()
        }
    }

    // MARK: 启动与登录

    /// 首次启动（用户同意免责声明后）：检测登录，有账号时自动登录，随后刷新课表。
    func startup() async {
        guard disclaimerAgreed, !startupCompleted else { return }
        startupCompleted = true
        let ok = await prepareRequest()
        if ok {
            await loadTimetable(
                term: ttTerm.isEmpty ? nil : ttTerm,
                campus: ttCampus.isEmpty ? nil : ttCampus
            )
        }
    }

    /// 数据请求前确认登录态。返回 false 表示明确未登录且自动登录失败。
    /// 网络异常导致无法判定时返回 true，由页面脚本兜底识别登录页。
    func prepareRequest() async -> Bool {
        if loggedIn == true { return true }
        if isAuthenticating {
            while isAuthenticating {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            if loggedIn == true { return true }
            if loggedIn == false { return false }
            return true
        }
        isAuthenticating = true
        defer { isAuthenticating = false }

        await resolveWebEntryIfNeeded()

        guard let check = await session.checkLogin() else {
            if WebSession.isWebVPN {
                loggedIn = false
                loginMessage = "无法连接 WebVPN/教务系统，请检查网络后重试"
                return false
            }
            // 无法判定登录态（网络或页面异常）时交由页面脚本兜底识别。
            return true
        }
        loggedIn = check.ok
        if check.ok {
            if !check.term.isEmpty {
                homeTerm = check.term
                term = check.term
            }
            sessionExpired = false
            return true
        }
        if WebSession.isWebVPN {
            loggedIn = false
            sessionExpired = false
            loginMessage = webVPNLoginMessage
            return false
        }
        if autoLoginEnabled, let saved = savedAccountForLogin() {
            return await performAutoLogin(saved)
        }
        loginMessage = accounts.isEmpty ? "还没有保存账号，请先在设置页登录" : "登录状态已失效，请在设置页重新登录"
        sessionExpired = true
        return false
    }

    private func performAutoLogin(_ account: SavedAccount) async -> Bool {
        await resolveWebEntryIfNeeded()
        if WebSession.isWebVPN {
            loggedIn = false
            sessionExpired = false
            loginMessage = webVPNLoginMessage
            return false
        }
        loginBusy = true
        defer { loginBusy = false }
        switch await session.autoLogin(account: account.account, password: account.password) {
        case .success(let term):
            loggedIn = true
            currentAccount = account.account
            defaults.set(account.account, forKey: SettingsKey.lastAccount)
            if !term.isEmpty {
                self.term = term
                homeTerm = term
            }
            loginMessage = "登录成功"
            sessionExpired = false
            autoRefreshDone.removeAll()
            return true
        case .failure(let message):
            loggedIn = false
            loginMessage = message
            return false
        }
    }

    /// 保存账号并立即登录。
    func saveAndLogin(account: String, password: String) async -> Bool {
        let name = account.trimmed
        guard !name.isEmpty, !password.isEmpty else {
            loginMessage = "请输入学号和密码"
            return false
        }
        accounts = KeychainStore.save(account: name, password: password)
        currentAccount = name
        defaults.set(name, forKey: SettingsKey.lastAccount)
        let saved = SavedAccount(account: name, password: password)
        return await performAutoLogin(saved)
    }

    func loginWithSavedAccount() async -> Bool {
        guard let saved = savedAccountForLogin() else {
            loginMessage = "还没有保存账号，请先输入学号和密码"
            return false
        }
        return await performAutoLogin(saved)
    }

    /// 设置页“检测登录状态”。
    func recheckLogin() async {
        if isAuthenticating { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        await resolveWebEntryIfNeeded()
        if let check = await session.checkLogin() {
            loggedIn = check.ok
            if check.ok {
                if !check.term.isEmpty {
                    homeTerm = check.term
                    term = check.term
                }
                loginMessage = "登录状态有效"
                sessionExpired = false
                autoRefreshDone.removeAll()
            } else {
                if WebSession.isWebVPN {
                    sessionExpired = false
                    loginMessage = webVPNLoginMessage
                } else {
                    loginMessage = "当前未登录"
                }
            }
        } else {
            loginMessage = "无法连接教务系统，请检查网络"
        }
    }

    func savedAccountForLogin() -> SavedAccount? {
        if let account = accounts.first(where: { $0.account == currentAccount }) {
            return account
        }
        return accounts.sorted { $0.updatedAt > $1.updatedAt }.first
    }

    func setDefaultAccount(_ account: String) {
        guard accounts.contains(where: { $0.account == account }) else { return }
        currentAccount = account
        defaults.set(account, forKey: SettingsKey.lastAccount)
    }

    func removeAccount(_ account: String) {
        accounts = KeychainStore.remove(account: account)
        if currentAccount == account {
            currentAccount = accounts.sorted { $0.updatedAt > $1.updatedAt }.first?.account ?? ""
        }
        defaults.set(currentAccount, forKey: SettingsKey.lastAccount)
    }

    func clearAccounts() {
        KeychainStore.clear()
        accounts = []
        currentAccount = ""
        defaults.removeObject(forKey: SettingsKey.lastAccount)
    }

    // MARK: 设置

    func setAutoLogin(_ enabled: Bool) {
        autoLoginEnabled = enabled
        defaults.set(enabled, forKey: SettingsKey.autoLogin)
    }

    func setThemeKey(_ key: String) {
        themeKey = key
        defaults.set(key, forKey: SettingsKey.theme)
    }

    func setDeveloperMode(_ enabled: Bool) {
        developerMode = enabled
        defaults.set(enabled, forKey: SettingsKey.developerMode)
    }

    /// 抢课助手总开关：默认关闭，开启前由设置页确认免责声明。
    func setGrabberEnabled(_ enabled: Bool) {
        grabberEnabled = enabled
        defaults.set(enabled, forKey: SettingsKey.grabberEnabled)
        activeGrabberController?.configureGrabber(
            isSelectCenter: true,
            enabled: enabled,
            config: grabberConfig
        )
    }

    func updateGrabberConfig(_ config: GrabberConfig) {
        let normalized = config.normalized()
        grabberConfig = normalized
        if let data = try? JSONEncoder().encode(normalized) {
            defaults.set(data, forKey: SettingsKey.grabberConfig)
        }
    }

    func agreeDisclaimer() {
        disclaimerAgreed = true
        defaults.set(true, forKey: SettingsKey.disclaimer)
    }

    func setExamsInTimetable(_ enabled: Bool) {
        examsInTimetable = enabled
        defaults.set(enabled, forKey: SettingsKey.examsInTimetable)
        if enabled, exam == nil {
            restoreExamCache()
        }
        rebuildEffectiveCourses()
    }

    // MARK: 缓存恢复

    private func restoreCaches() {
        if let raw = DiskCache.loadString(key: CacheKey.timetable),
           let data = Parser.timetable(raw), !data.isLogin {
            timetable = data
            timetableFromCache = true
            ttTerm = data.selectedTerm
            ttCampus = data.selectedCampus
            maxWeek = data.maxWeek
            weekAnchor = DateUtil.anchor(forTerm: data.selectedTerm) ?? currentTermAnchor
            realWeek = DateUtil.realWeek(anchor: currentTermAnchor ?? weekAnchor)
            currentWeek = min(max(realWeek, 1), maxWeek)
        }
        if let raw = DiskCache.loadString(key: CacheKey.exams),
           let data = Parser.exam(raw), !data.isLogin {
            exam = data
            examFromCache = true
            if !data.selectedTerm.isEmpty { examTerm = data.selectedTerm }
            if !data.selectedCategory.isEmpty { examCategory = data.selectedCategory }
        }
        if let raw = DiskCache.loadString(key: CacheKey.grades),
           let data = Parser.grades(raw), !data.isLogin {
            grade = data
            gradeFromCache = true
            if !data.selectedTerm.isEmpty { gradeTerm = data.selectedTerm }
            if !data.selectedKind.isEmpty { gradeKind = data.selectedKind }
        }
        if let raw = DiskCache.loadString(key: CacheKey.courseScores),
           let data = Parser.courseScore(raw), !data.isLogin {
            courseScore = data
            courseScoreFromCache = true
        }
        if let raw = DiskCache.loadString(key: CacheKey.trainingPlan),
           let data = Parser.trainingPlan(raw), !data.isLogin {
            trainingPlan = data
            trainingPlanFromCache = true
        }
    }

    private func restoreExamCache() {
        guard exam == nil else { return }
        if let raw = DiskCache.loadString(key: CacheKey.exams),
           let data = Parser.exam(raw), !data.isLogin {
            exam = data
            examFromCache = true
            if examTerm.isEmpty { examTerm = data.selectedTerm }
            if examCategory.isEmpty { examCategory = data.selectedCategory }
        }
    }

    /// 清除业务缓存（保留账号、设置与本地课程编辑）。
    func clearCaches() {
        DiskCache.removeAll()
        timetable = nil
        timetableError = nil
        timetableFromCache = false
        ttTerm = ""
        ttCampus = ""
        exam = nil
        examError = nil
        examFromCache = false
        examTerm = ""
        examCategory = ""
        grade = nil
        gradeError = nil
        gradeFromCache = false
        gradeTerm = ""
        gradeKind = ""
        courseScore = nil
        courseScoreError = nil
        courseScoreFromCache = false
        courseScoreFilters = CourseScoreFilters()
        trainingPlan = nil
        trainingPlanError = nil
        trainingPlanFromCache = false
        trainingPlanFilters = TrainingPlanFilters()
        autoRefreshDone.removeAll()
        rebuildEffectiveCourses()
    }

    // MARK: 首次自动刷新（每个页面每进程一次）

    func autoRefreshExamIfNeeded() async {
        guard !autoRefreshDone.contains("exam") else { return }
        guard await prepareRequest() else { return }
        autoRefreshDone.insert("exam")
        await loadExams(
            term: examTerm.isEmpty ? nil : examTerm,
            category: examCategory.isEmpty ? nil : examCategory,
            silent: true
        )
    }

    func autoRefreshGradeIfNeeded() async {
        guard !autoRefreshDone.contains("grade") else { return }
        guard await prepareRequest() else { return }
        autoRefreshDone.insert("grade")
        await loadGrades(
            term: gradeTerm.isEmpty ? nil : gradeTerm,
            kind: gradeKind.isEmpty ? nil : gradeKind,
            silent: true
        )
    }

    func autoRefreshCourseScoreIfNeeded() async {
        guard !autoRefreshDone.contains("courseScore") else { return }
        guard await prepareRequest() else { return }
        autoRefreshDone.insert("courseScore")
        await loadCourseScores(filters: courseScoreFilters, silent: true)
    }

    func autoRefreshTrainingPlanIfNeeded() async {
        guard !autoRefreshDone.contains("trainingPlan") else { return }
        guard await prepareRequest() else { return }
        autoRefreshDone.insert("trainingPlan")
        await loadTrainingPlan(filters: trainingPlanFilters, silent: true)
    }
}
