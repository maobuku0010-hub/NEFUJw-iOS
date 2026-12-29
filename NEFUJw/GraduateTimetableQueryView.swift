import Foundation
import SwiftUI

@MainActor
final class GraduateTimetableViewModel: ObservableObject {
    @Published var selectedTerm = ""
    @Published var records: [PortalRecord] = []
    @Published var total = 0
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?

    func load(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        records = []
        total = 0
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        if selectedTerm.isEmpty {
            let options = app.portalTermOptions
            selectedTerm = options.first(where: { $0.value == app.homeTerm })?.value
                ?? options.first?.value
                ?? app.homeTerm
        }
        guard !selectedTerm.isEmpty else {
            error = "请先选择学年学期"
            return
        }

        var api = URLComponents(string: WebSession.base + "/jsxsd/kbxx/yjskbList")
        api?.queryItems = [
            URLQueryItem(name: "pageNum", value: "1"),
            URLQueryItem(name: "pageSize", value: "200"),
            URLQueryItem(name: "xnxqid", value: selectedTerm)
        ]
        let baseURL = URL(string: WebSession.base + "/jsxsd/kbxx/yjskbcx")!

        guard let apiURL = api?.url,
              let response = await app.session.fetchText(url: apiURL, base: baseURL) else {
            error = "研究生课表加载失败，请检查网络后重试"
            return
        }
        if response.isLogin {
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return
        }
        guard response.status == 200,
              let root = Parser.object(response.text),
              let rawItems = (root["data"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else {
            error = response.error.isEmpty ? "研究生课表解析失败" : response.error
            return
        }
        total = Parser.int(root["count"])
        records = rawItems.enumerated().compactMap { item -> PortalRecord? in
            let index = item.offset
            let row = item.element
            func value(_ key: String) -> String { Parser.string(row[key]) }
            var fields: [(label: String, value: String)] = []
            func add(_ label: String, _ key: String) {
                let v = value(key)
                if !v.isEmpty { fields.append((label, v)) }
            }
            add("学年学期", "xqmc")
            add("课程编号", "kch")
            add("学分", "xf")
            add("学时", "zxs")
            add("课程类别", "kclb")
            add("课程性质", "kcxz")
            add("课程属性", "kcsx")
            add("考核方式", "khfs")
            add("开课周次", "kkzc")
            add("开课星期", "kkxq")
            add("开课节次", "kkjc")
            add("教室编号", "jsbh")
            add("教室名称", "jiaosmc")
            add("教师姓名", "xm")
            let title = value("kcmc")
            return PortalRecord(
                id: "graduate-\(selectedTerm)-\(index)-\(value("kch"))",
                title: title.isEmpty ? "研究生课程" : title,
                fields: fields
            )
        }
        if total == 0 { total = records.count }
    }
}

@MainActor
struct GraduateTimetableQueryView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = GraduateTimetableViewModel()

    private var termOptions: [TermOption] {
        app.portalTermOptions
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            content
        }
        .navigationTitle("研究生课表查询")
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
                    .accessibilityLabel("刷新研究生课表")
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

    private var filterBar: some View {
        HStack {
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
            Spacer()
            if model.hasLoaded {
                Text("共 \(model.total) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var content: some View {
        if model.records.isEmpty {
            if model.loading || !model.hasLoaded {
                LoadingState("正在加载研究生课表…")
            } else if let error = model.error {
                ErrorState(message: error) {
                    reload()
                }
            } else {
                EmptyState(
                    "暂无研究生课程",
                    systemImage: "calendar.badge.clock",
                    message: "当前学期没有查询到研究生课程"
                )
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let error = model.error {
                        NoticeBanner(
                            text: error,
                            systemImage: "exclamationmark.triangle",
                            tint: .orange,
                            actionTitle: "重试",
                            action: { reload() }
                        )
                    }
                    LazyVStack(spacing: 10) {
                        ForEach(model.records) { record in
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

    private func reload() {
        Task { @MainActor in
            await model.load(app: app)
        }
    }
}
