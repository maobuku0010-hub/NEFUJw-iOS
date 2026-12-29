import Foundation
import SwiftUI

enum SelectionLogKind: String, CaseIterable, Identifiable, Hashable {
    case selected = "xkrz"
    case dropped = "tkrz"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .selected: return "选课日志"
        case .dropped: return "退课日志"
        }
    }
}

@MainActor
final class SelectionResultsViewModel: ObservableObject {
    @Published var kind: SelectionLogKind = .selected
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

        var api = URLComponents(string: WebSession.base + "/jsxsd/xkgl/loadXsxkjgList")
        var queryItems = [
            URLQueryItem(name: "lx", value: kind.rawValue),
            URLQueryItem(name: "type", value: "list"),
            URLQueryItem(name: "pageNum", value: "1"),
            URLQueryItem(name: "pageSize", value: "200"),
            URLQueryItem(name: "xnxqid", value: selectedTerm)
        ]
        if kind == .dropped {
            queryItems.append(URLQueryItem(name: "cxsj", value: "tkjg"))
        }
        api?.queryItems = queryItems

        var base = URLComponents(string: WebSession.base + "/jsxsd/xkgl/loadXsxkjgList")
        base?.queryItems = [URLQueryItem(name: "lx", value: kind.rawValue)]

        guard let apiURL = api?.url,
              let baseURL = base?.url,
              let response = await app.session.fetchText(url: apiURL, base: baseURL) else {
            error = "选课结果加载失败，请检查网络后重试"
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
            error = response.error.isEmpty ? "选课结果解析失败" : response.error
            return
        }
        total = Parser.int(root["count"])
        records = rawItems.enumerated().compactMap { item -> PortalRecord? in
            makeRecord(row: item.element, index: item.offset)
        }
        if total == 0 { total = records.count }
    }

    private func makeRecord(row: [String: Any], index: Int) -> PortalRecord? {
        func value(_ key: String) -> String {
            Parser.string(row[key])
        }
        var fields: [(label: String, value: String)] = []
        func add(_ label: String, _ value: String, fallback: String = "") {
            let text = value.isEmpty ? fallback : value
            guard !text.isEmpty else { return }
            fields.append((label, text))
        }

        switch kind {
        case .selected:
            let title = value("kc_mc").isEmpty ? value("kcmc") : value("kc_mc")
            add("课程编号", value("kch"))
            add("上课教师", value("xm").isEmpty ? value("skjs") : value("xm"))
            add("学分", value("xf"))
            add("总学时", value("zxs"))
            add("课程属性", value("kclb_mc").isEmpty ? value("kcsxmc") : value("kclb_mc"))
            add("考核方式", value("ksfs"))
            add("选课标记", value("xkbj"))
            add("选课方式", value("xkfsmc"))
            add("开课单位", value("yx_mc"))
            add("上课时间", value("sksj"))
            add("上课地点", value("skdd"))
            add("开课课程", value("ktmc"))
            let identifier = "\(kind.rawValue)-\(selectedTerm)-\(index)-\(value("jx0404id"))-\(value("kch"))"
            return PortalRecord(
                id: identifier,
                title: title.isEmpty ? "选课记录" : title,
                fields: fields
            )

        case .dropped:
            let name = value("kc_mc").isEmpty ? value("kcmc") : value("kc_mc")
            let direction = value("fzmc")
            let title = name + (direction.isEmpty ? "" : "[\(direction)]")
            add("通知单编号", value("jx0404id"))
            add("课程编号", value("kch"))
            add("学分", value("xf"))
            add("课程属性", value("kcsxmc"))
            add("上课教师", value("skls"))
            add("上课时间", value("sksj"))
            add("退课类型", value("tklx"))
            add("退课时间", value("tksj"))
            add("退课操作人", value("tkczr"), fallback: "系统")
            add("退课说明", value("tksm"))
            add("考核方式", value("ksfs"))
            add("选课方式", value("xkfsmc"))
            let identifier = "\(kind.rawValue)-\(selectedTerm)-\(index)-\(value("jx0404id"))-\(value("kch"))"
            return PortalRecord(
                id: identifier,
                title: title.isEmpty ? "退课记录" : title,
                fields: fields
            )
        }
    }
}

@MainActor
struct SelectionResultsView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = SelectionResultsViewModel()

    private var termOptions: [TermOption] {
        app.portalTermOptions
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            content
        }
        .navigationTitle("选课结果查询")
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
                    .accessibilityLabel("刷新选课结果")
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
        VStack(spacing: 8) {
            Picker(
                "日志类型",
                selection: Binding(
                    get: { model.kind },
                    set: { newValue in
                        guard newValue != model.kind else { return }
                        model.kind = newValue
                        reload()
                    }
                )
            ) {
                ForEach(SelectionLogKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(model.loading)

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
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var content: some View {
        if model.records.isEmpty {
            if model.loading || !model.hasLoaded {
                LoadingState("正在加载选课结果…")
            } else if let error = model.error {
                ErrorState(message: error) {
                    reload()
                }
            } else {
                EmptyState(
                    model.kind == .selected ? "暂无选课记录" : "暂无退课记录",
                    systemImage: "checklist",
                    message: "当前学期没有对应的教务记录"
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
