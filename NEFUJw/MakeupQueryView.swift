import Foundation
import SwiftUI

@MainActor
final class MakeupQueryViewModel: ObservableObject {
    @Published var selectedTerm = ""
    @Published var available: [PortalRecord] = []
    @Published var registered: [PortalRecord] = []
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?
    @Published var sourceUnavailable = false

    private enum ListResult {
        case success([PortalRecord])
        case notAvailable
        case login
        case failure(String)
    }

    func load(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        sourceUnavailable = false
        available = []
        registered = []
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        if selectedTerm.isEmpty {
            selectedTerm = app.portalTermOptions.first(where: { $0.value == app.homeTerm })?.value
                ?? app.portalTermOptions.first?.value
                ?? app.homeTerm
        }
        guard !selectedTerm.isEmpty else {
            error = "请先选择学年学期"
            return
        }

        let availableResult = await fetchList(type: "list0", registered: false, app: app)
        let registeredResult = await fetchList(type: "list1", registered: true, app: app)

        var failed = false
        switch availableResult {
        case .success(let records):
            available = records
        case .notAvailable:
            sourceUnavailable = true
        case .login:
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return
        case .failure(let message):
            failed = true
            error = message
        }

        switch registeredResult {
        case .success(let records):
            registered = records
        case .notAvailable:
            sourceUnavailable = true
        case .login:
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return
        case .failure(let message):
            failed = true
            if error == nil { error = message }
        }

        if failed, available.isEmpty, registered.isEmpty, error == nil {
            error = "补考列表加载失败，请稍后重试"
        }
    }

    private func fetchList(type: String, registered: Bool, app: AppModel) async -> ListResult {
        var api = URLComponents(string: WebSession.base + "/jsxsd/kscj/bkbm_query")
        api?.queryItems = [
            URLQueryItem(name: "type", value: type),
            URLQueryItem(name: "pageNum", value: "1"),
            URLQueryItem(name: "pageSize", value: "200"),
            URLQueryItem(name: "xnxqid", value: selectedTerm)
        ]
        guard let apiURL = api?.url,
              let response = await app.session.fetchText(url: apiURL, base: WebSession.makeupQueryURL) else {
            return .failure("补考列表加载失败，请检查网络后重试")
        }
        if response.isLogin {
            return .login
        }
        guard response.status == 200 else {
            return .failure("补考列表加载失败（HTTP \(response.status)）")
        }
        let trimmed = response.text.trimmed
        if trimmed.hasPrefix("<") {
            // 当前教务接口在无数据时会返回整页 HTML；页面中同样没有可解析的补考记录。
            return .notAvailable
        }
        guard let root = Parser.object(trimmed),
              let rawItems = (root["data"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else {
            return .failure("补考列表解析失败")
        }
        let records = rawItems.enumerated().compactMap { item -> PortalRecord? in
            let row = item.element
            let index = item.offset
            func value(_ key: String) -> String { Parser.string(row[key]) }
            var fields: [(label: String, value: String)] = []
            func add(_ label: String, _ key: String, fallback: String = "") {
                let v = value(key)
                let text = v.isEmpty ? fallback : v
                if !text.isEmpty { fields.append((label, text)) }
            }
            add("开课学期", "kkxq")
            add("课程编号", "kch")
            add("考试性质", "ksxzmc")
            add("课程属性", "kclbmc")
            add("学时", "zxs")
            add("学分", "xf")
            add("总成绩", "zcj")
            if registered {
                add("是否缴费", "sfjf")
                add("报名时间", "bmsj")
                add("报名状态", "sfkbm", fallback: "")
                if fields.last?.label == "报名状态" {
                    // 统一用教务页面的“报名按钮是否可操作”来判断当前状态。
                    fields[fields.count - 1].value = value("sfkbm") == "1" ? "可在浏览器中取消" : "已报名"
                }
            } else if !value("sfkbm").isEmpty {
                add("报名状态", "", fallback: value("sfkbm") == "1" ? "可报名" : "不可报名")
            }
            let title = value("kcmc")
            return PortalRecord(
                id: "makeup-\(registered ? "registered" : "available")-\(selectedTerm)-\(index)-\(value("cj0716id"))-\(value("kch"))",
                title: title.isEmpty ? "补考课程" : title,
                fields: fields
            )
        }
        return .success(records)
    }
}

@MainActor
struct MakeupQueryView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.openURL) private var openURL
    @StateObject private var model = MakeupQueryViewModel()

    private var termOptions: [TermOption] {
        app.portalTermOptions
    }

    var body: some View {
        VStack(spacing: 0) {
            topControls
            content
        }
        .navigationTitle("学生补考查询")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.loading {
                    ProgressView()
                } else {
                    Button {
                        reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新补考列表")
                }
            }
        }
        .task {
            if model.selectedTerm.isEmpty {
                model.selectedTerm = termOptions.first(where: { $0.value == app.homeTerm })?.value
                    ?? termOptions.first?.value
                    ?? app.homeTerm
            }
            await model.load(app: app)
        }
    }

    private var topControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                OptionMenu(
                    title: "学年学期",
                    options: termOptions,
                    selected: model.selectedTerm,
                    disabled: model.loading
                ) { value in
                    guard value != model.selectedTerm else { return }
                    model.selectedTerm = value
                    reload()
                }

                Spacer(minLength: 4)

                Button {
                    openURL(WebSession.makeupQueryURL)
                } label: {
                    Label("报名/取消", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.loading)
            }

            Text("查询为只读原生页面；报名、取消报名会修改教务数据，请在系统默认浏览器中完成。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var content: some View {
        if model.loading || !model.hasLoaded {
            LoadingState("正在加载补考列表…")
        } else if let error = model.error, model.available.isEmpty, model.registered.isEmpty {
            ErrorState(message: error) {
                reload()
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let error = model.error {
                        NoticeBanner(
                            text: error,
                            systemImage: "exclamationmark.triangle",
                            tint: .orange,
                            actionTitle: "重试",
                            action: { reload() }
                        )
                    }
                    if model.sourceUnavailable {
                        NoticeBanner(
                            text: "教务系统当前未返回补考列表数据（可能当前没有可查询项目）。如确有补考，请使用默认浏览器页面查看或办理。",
                            systemImage: "info.circle",
                            tint: .orange,
                            actionTitle: "重试",
                            action: { reload() }
                        )
                    }

                    sectionTitle("可报名补考")
                    if model.available.isEmpty {
                        emptyHint("当前学期没有可报名的补考")
                    } else {
                        ForEach(model.available) { record in
                            PortalRecordCard(record: record)
                        }
                    }

                    sectionTitle("已报名补考")
                    if model.registered.isEmpty {
                        emptyHint("当前学期没有已报名的补考")
                    } else {
                        ForEach(model.registered) { record in
                            PortalRecordCard(record: record)
                        }
                    }
                }
                .padding(12)
            }
            .refreshable {
                await model.load(app: app)
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 2)
            .padding(.top, 2)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 2)
            .padding(.bottom, 4)
    }

    private func reload() {
        Task { @MainActor in
            await model.load(app: app)
        }
    }
}
