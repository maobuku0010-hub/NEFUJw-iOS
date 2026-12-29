import SwiftUI

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var account = ""
    @State private var password = ""
    @State private var confirmResetCourses = false
    @State private var confirmClearCache = false
    @State private var confirmClearAccounts = false
    @State private var pendingGrabberAgree = false
    @State private var showUpdateChecker = false

    var body: some View {
        NavigationStack {
            Form {
                webEntrySection
                accountSection
                timetableSection
                grabberSection
                themeSection
                developerSection
                aboutSection
            }
            .navigationTitle("设置")
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                if account.isEmpty {
                    account = model.currentAccount
                }
            }
            .sheet(isPresented: $showUpdateChecker) {
                UpdateCheckView()
            }
        }
    }

    // MARK: 账号与登录

    private var webEntrySection: some View {
        Section {
            Picker(
                "教务入口",
                selection: Binding(
                    get: { model.webEntryMode },
                    set: { mode in
                        Task { @MainActor in await model.setWebEntry(mode) }
                    }
                )
            ) {
                ForEach(WebEntryMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .disabled(model.webEntryBusy || model.loginBusy)

            HStack {
                Text("当前线路")
                Spacer()
                if model.webEntryBusy {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text(model.activeWebEntryTitle)
                        .foregroundStyle(.secondary)
                }
            }

            if model.isWebVPNActive {
                Text("WebVPN 需要统一身份认证（学号/密码 + 图形验证码）。请点下方“应用内登录”完成登录，返回后点“检测登录状态”；登录页勾选“7天免登录”可减少重复验证。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("教务入口")
        } footer: {
            Text("自动：优先直连 jwxt.nefu.edu.cn，连接失败时切换到 WebVPN。直连不稳定时可直接选 WebVPN。")
        }
    }

    private var statusText: String {
        if model.loggedIn == true { return "已登录" }
        if model.loggedIn == false { return "未登录" }
        return "未检测"
    }

    private var statusColor: Color {
        if model.loggedIn == true { return .green }
        if model.loggedIn == false { return .orange }
        return .secondary
    }

    private var accountSection: some View {
        Section {
            HStack {
                Text("登录状态")
                Spacer()
                Text(statusText)
                    .foregroundStyle(statusColor)
            }
            if !model.term.isEmpty {
                HStack {
                    Text("当前学期")
                    Spacer()
                    Text(model.term)
                        .foregroundStyle(.secondary)
                }
            }

            Toggle("自动登录", isOn: Binding(
                get: { model.autoLoginEnabled },
                set: { model.setAutoLogin($0) }
            ))

            TextField("学号", text: $account)
                .keyboardType(.numberPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("密码", text: $password)
                .textContentType(.password)

            Button {
                Task { @MainActor in await saveAndLogin() }
            } label: {
                HStack(spacing: 6) {
                    if model.loginBusy {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text("保存并登录")
                }
            }
            .disabled(account.trimmed.isEmpty || password.isEmpty || model.loginBusy)

            Button("用已保存账号登录") {
                Task { @MainActor in await loginWithSaved() }
            }
            .disabled(model.accounts.isEmpty || model.loginBusy)

            Button("检测登录状态") {
                Task { @MainActor in await model.recheckLogin() }
            }
            .disabled(model.loginBusy)

            NavigationLink {
                WebToolView(title: "应用内登录", path: WebSession.homePath, urlOverride: WebSession.loginEntryURL, onFinish: {
                    Task { @MainActor in await model.recheckLogin() }
                })
            } label: {
                Label(
                    model.isWebVPNActive ? "应用内登录（WebVPN 统一身份认证）" : "应用内登录（同步教务会话）",
                    systemImage: "person.crop.circle"
                )
            }

            if !model.loginMessage.isEmpty {
                Text(model.loginMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if model.sessionExpired {
                Text("登录会话已失效，请重新登录；刷新数据时也会自动尝试登录。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if !model.accounts.isEmpty {
                ForEach(model.accounts) { item in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.account)
                            Text(item.account == model.currentAccount ? "默认账号" : "已保存账号")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if item.account != model.currentAccount {
                            Button("设为默认") {
                                model.setDefaultAccount(item.account)
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                        Button("删除", role: .destructive) {
                            model.removeAccount(item.account)
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }
                }
                Button("清除全部账号密码", role: .destructive) {
                    confirmClearAccounts = true
                }
                .confirmationDialog(
                    "清除全部账号",
                    isPresented: $confirmClearAccounts,
                    titleVisibility: .visible
                ) {
                    Button("清除", role: .destructive) {
                        model.clearAccounts()
                        password = ""
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("将删除本机 Keychain 中保存的全部学号和密码，操作不可撤销。")
                }
            }
        } header: {
            Text("账号与登录")
        } footer: {
            Text(model.isWebVPNActive
                ? "当前为 WebVPN 线路：账号密码只存本机 Keychain（ThisDeviceOnly），不会上传任何服务器。统一身份认证需要图形验证码，无法自动登录；请在下方“应用内登录”完成登录后，返回点“检测登录状态”。"
                : "保存账号后可在启动时静默登录；密码只存本机 Keychain（ThisDeviceOnly），不会上传任何服务器。自动登录失败时，可打开“应用内登录”完成登录，再回到这里点“检测登录状态”。")
        }
    }

    // MARK: 课表与缓存

    private var timetableSection: some View {
        Section {
            Toggle("考试加入课表", isOn: Binding(
                get: { model.examsInTimetable },
                set: { model.setExamsInTimetable($0) }
            ))
            Button("恢复教务原始课表") {
                confirmResetCourses = true
            }
            .confirmationDialog(
                "恢复教务原始课表",
                isPresented: $confirmResetCourses,
                titleVisibility: .visible
            ) {
                Button("恢复", role: .destructive) { model.resetLocalCourses() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清除本机新增与编辑的课程，只影响本机显示，不会修改教务系统数据。")
            }
            Button("清除本地缓存") {
                confirmClearCache = true
            }
            .confirmationDialog(
                "清除本地缓存",
                isPresented: $confirmClearCache,
                titleVisibility: .visible
            ) {
                Button("清除", role: .destructive) { model.clearCaches() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将删除本机缓存的课表、考试、成绩等数据，不影响账号与本地课程编辑。清除后需重新联网获取。")
            }
        } header: {
            Text("课表与缓存")
        } footer: {
            Text("开启后考试安排会按时间和节次叠加到课表，以橙色圆点标记；本机新增课程以蓝色圆点标记。本地编辑不会修改教务系统数据。")
        }
    }

    // MARK: 选课辅助

    private var grabberSection: some View {
        Section {
            Toggle("抢课助手", isOn: Binding(
                get: { model.grabberEnabled },
                set: { checked in
                    if checked {
                        pendingGrabberAgree = true
                    } else {
                        model.setGrabberEnabled(false)
                    }
                }
            ))
            .confirmationDialog(
                "抢课助手免责声明",
                isPresented: $pendingGrabberAgree,
                titleVisibility: .visible
            ) {
                Button("同意并开启") { model.setGrabberEnabled(true) }
                Button("不同意", role: .cancel) {}
            } message: {
                Text("此部分涉及教务接口调用，仅用于技术学习与交流，请勿用于正式选课环节；由此造成的一切后果由使用者本人自行承担，与开发者及本应用无关，并请遵守所在学校教务系统的使用规定。\n\n同意后才会开启功能入口，可随时在设置中关闭。")
            }
            if model.grabberEnabled {
                Text("已开启。进入“工具 → 抢课助手选课页”后，点右上角闪电按钮打开控制面板；请保持应用在前台并停留在此页面运行。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("选课辅助")
        } footer: {
            Text("默认关闭，开启前须同意免责声明。关闭后会立即停止正在运行的抢课任务并隐藏入口。")
        }
    }

    // MARK: 主题色

    private var themeSection: some View {
        Section("主题色") {
            ForEach(AppTheme.palettes) { palette in
                Button {
                    model.setThemeKey(palette.key)
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(palette.color)
                            .frame(width: 20, height: 20)
                        Text(palette.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        if model.themeKey == palette.key {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: 开发者

    private var developerSection: some View {
        Section {
            Toggle("开发者模式", isOn: Binding(
                get: { model.developerMode },
                set: { model.setDeveloperMode($0) }
            ))
        } header: {
            Text("开发者选项")
        } footer: {
            Text("开启后，应用内网页工具栏会显示查看与复制页面源码的入口，仅供调试使用。")
        }
    }

    // MARK: 项目信息

    private var aboutSection: some View {
        Section {
            HStack {
                Text("应用")
                Spacer()
                Text("Linda教务")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("版本")
                Spacer()
                Text(appVersion)
                    .foregroundStyle(.secondary)
            }
            Button {
                showUpdateChecker = true
            } label: {
                Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
            }
            Link("GitHub 开源仓库", destination: AppUpdateConfig.projectURL)
            Link("最新版本发布页", destination: AppUpdateConfig.releasesURL)
            Link("开源许可证（MIT）", destination: AppUpdateConfig.licenseURL)
            Link("安卓版参考项目（kkkank/NEFUJwApp）", destination: AppUpdateConfig.androidURL)
            Link("安卓版项目官网", destination: AppUpdateConfig.androidWebsiteURL)
            Link("教务系统（当前线路：\(model.activeWebEntryTitle)）", destination: WebSession.homeURL)
            Text("本应用通过 WebView 加载教务系统页面并解析 DOM 展示数据，数据来自页面本身；账号信息与教务数据不会上传到第三方服务器。检查更新时仅访问 GitHub API 获取公开版本信息，不上传任何个人或教务数据。本项目为第三方个人开发的开源学习交流作品，与学校及教务系统官方无关，仅供学习交流。")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("项目信息")
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version)（build \(build)）"
    }

    // MARK: 操作

    private func saveAndLogin() async {
        let success = await model.saveAndLogin(account: account, password: password)
        if success {
            password = ""
            await model.loadTimetable(
                term: model.ttTerm.isEmpty ? nil : model.ttTerm,
                campus: model.ttCampus.isEmpty ? nil : model.ttCampus
            )
        }
    }

    private func loginWithSaved() async {
        let success = await model.loginWithSavedAccount()
        if success {
            await model.loadTimetable(
                term: model.ttTerm.isEmpty ? nil : model.ttTerm,
                campus: model.ttCampus.isEmpty ? nil : model.ttCampus
            )
        }
    }
}
