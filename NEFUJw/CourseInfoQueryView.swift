import Foundation
import SwiftUI

struct CourseInfoAdvancedFilters: Equatable {
    var openUnit = ""
    var studyUnit = ""
    var grade = ""
    var major = ""
    var attribute = ""
    var nature = ""

    var activeCount: Int {
        [openUnit, studyUnit, grade, major, attribute, nature].filter { !$0.isEmpty }.count
    }
}

struct CourseInfoFilters: Equatable {
    var term = ""
    var keyword = ""
    var advanced = CourseInfoAdvancedFilters()
}

struct CourseInfoOptions {
    var terms: [TermOption] = []
    var openUnits: [TermOption] = []
    var studyUnits: [TermOption] = []
    var grades: [TermOption] = []
    var majors: [TermOption] = []
    var attributes: [TermOption] = []
    var natures: [TermOption] = []
    var loaded = false
}

@MainActor
final class CourseInfoViewModel: ObservableObject {
    let pageSize = 100

    @Published var filters = CourseInfoFilters()
    @Published var options = CourseInfoOptions()
    @Published var records: [PortalRecord] = []
    @Published var total = 0
    @Published var currentPage = 1
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?

    var totalPages: Int {
        max(1, Int(ceil(Double(total) / Double(pageSize))))
    }

    func load(app: AppModel, page targetPage: Int) async {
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
        if filters.term.isEmpty {
            filters.term = app.homeTerm
            if filters.term.isEmpty {
                filters.term = app.portalTermOptions.first?.value ?? ""
            }
        }
        if !options.loaded {
            guard await fetchOptions(app: app) else { return }
        }
        if filters.term.isEmpty {
            filters.term = options.terms.first?.value
                ?? app.portalTermOptions.first?.value
                ?? app.homeTerm
        }
        guard !filters.term.isEmpty else {
            error = "请先选择学年学期"
            return
        }
        _ = await fetchData(app: app, page: max(1, targetPage))
    }

    private func fetchOptions(app: AppModel) async -> Bool {
        guard let json = await app.session.harvest(
            url: WebSession.courseInfoURL,
            script: Scripts.formSelectOptions
        ), let root = Parser.object(json) else {
            error = "开课课程筛选条件加载失败，请检查网络后重试"
            return false
        }
        if Parser.bool(root["login"]) {
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return false
        }
        guard let selects = root["selects"] as? [String: Any] else {
            error = "开课课程筛选条件解析失败"
            return false
        }

        var loaded = CourseInfoOptions()
        loaded.terms = parseSelectOptions(selects["xnxqid"])
        loaded.openUnits = parseSelectOptions(selects["kkyx"])
        loaded.studyUnits = parseSelectOptions(selects["skyx"])
        loaded.grades = parseSelectOptions(selects["sknj"])
        loaded.majors = parseSelectOptions(selects["skzy"])
        loaded.attributes = parseSelectOptions(selects["kcsx"])
        loaded.natures = parseSelectOptions(selects["kcxz"])
        if loaded.terms.isEmpty {
            loaded.terms = app.portalTermOptions
        }
        loaded.loaded = true
        options = loaded
        return true
    }

    private func fetchData(app: AppModel, page: Int) async -> Bool {
        var api = URLComponents(string: WebSession.base + "/jsxsd/xkgl/loadKkkcxxList")
        let advanced = filters.advanced
        api?.queryItems = [
            URLQueryItem(name: "pageNum", value: String(page)),
            URLQueryItem(name: "pageSize", value: String(pageSize)),
            URLQueryItem(name: "xnxqid", value: filters.term),
            URLQueryItem(name: "kkyx", value: advanced.openUnit),
            URLQueryItem(name: "skyx", value: advanced.studyUnit),
            URLQueryItem(name: "sknj", value: advanced.grade),
            URLQueryItem(name: "skzy", value: advanced.major),
            URLQueryItem(name: "kcsx", value: advanced.attribute),
            URLQueryItem(name: "kcxz", value: advanced.nature),
            URLQueryItem(name: "kcmc", value: filters.keyword.trimmed)
        ]
        guard let apiURL = api?.url,
              let response = await app.session.fetchText(url: apiURL, base: WebSession.courseInfoURL) else {
            error = "开课课程加载失败，请检查网络后重试"
            return false
        }
        if response.isLogin {
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return false
        }
        guard response.status == 200,
              let root = Parser.object(response.text),
              let rawItems = (root["data"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else {
            error = response.error.isEmpty ? "开课课程解析失败" : response.error
            return false
        }

        total = Parser.int(root["count"])
        let records = rawItems.enumerated().compactMap { item -> PortalRecord? in
            let index = item.offset
            let row = item.element
            func value(_ key: String) -> String { Parser.string(row[key]) }
            var fields: [(label: String, value: String)] = []
            func add(_ label: String, _ key: String) {
                let v = value(key)
                if !v.isEmpty { fields.append((label, v)) }
            }
            add("学年学期", "xnxqmc")
            add("课程编号", "kch")
            add("上课教师", "skjs")
            add("上课时间", "sksj")
            add("上课地点", "skdd")
            add("开课周次", "skzc")
            add("上课班级", "skbj")
            add("考核方式", "khfs")
            add("学分", "xf")
            let title = value("kcmc")
            return PortalRecord(
                id: "course-\(filters.term)-\(page)-\(index)-\(value("jx0404id"))-\(value("kch"))",
                title: title.isEmpty ? "课程" : title,
                fields: fields
            )
        }
        self.records = records
        currentPage = page
        if total == 0 { currentPage = 1 }
        if total > 0, currentPage > totalPages { currentPage = totalPages }
        return true
    }
}

private func parseSelectOptions(_ raw: Any?) -> [TermOption] {
    guard let items = raw as? [Any] else { return [] }
    var seen = Set<String>()
    var result: [TermOption] = []
    for item in items {
        guard let object = item as? [String: Any] else { continue }
        let value = Parser.string(object["value"])
        guard !value.isEmpty, !seen.contains(value) else { continue }
        seen.insert(value)
        let label = Parser.string(object["label"])
        result.append(TermOption(value: value, label: label.isEmpty ? value : label))
    }
    return result
}

@MainActor
struct CourseInfoQueryView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = CourseInfoViewModel()
    @State private var keywordDraft = ""
    @State private var advancedDraft = CourseInfoAdvancedFilters()
    @State private var showAdvanced = false

    private var termOptions: [TermOption] {
        model.options.terms.isEmpty ? app.portalTermOptions : model.options.terms
    }

    var body: some View {
        VStack(spacing: 0) {
            topControls
            content
        }
        .navigationTitle("开课课程信息查询")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.loading {
                    ProgressView()
                } else {
                    Button {
                        reload(page: model.currentPage)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新开课课程")
                }
            }
        }
        .task {
            keywordDraft = model.filters.keyword
            await model.load(app: app, page: 1)
        }
        .sheet(isPresented: $showAdvanced) {
            CourseInfoAdvancedFilterSheet(
                draft: $advancedDraft,
                options: model.options,
                onApply: {
                    model.filters.advanced = advancedDraft
                    reload(page: 1)
                }
            )
        }
    }

    private var topControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                OptionMenu(
                    title: "学年学期",
                    options: termOptions,
                    selected: model.filters.term,
                    disabled: model.loading
                ) { value in
                    guard value != model.filters.term else { return }
                    model.filters.term = value
                    reload(page: 1)
                }

                Spacer(minLength: 0)

                Button {
                    advancedDraft = model.filters.advanced
                    showAdvanced = true
                } label: {
                    HStack(spacing: 4) {
                        Label("高级筛选", systemImage: "slider.horizontal.3")
                        if model.filters.advanced.activeCount > 0 {
                            Text("\(model.filters.advanced.activeCount)")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15))
                                .clipShape(Capsule())
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.loading || !model.options.loaded)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("课程名称或编号", text: $keywordDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { applyKeyword() }
                if !keywordDraft.isEmpty {
                    Button {
                        keywordDraft = ""
                        applyKeyword()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空搜索")
                }
                Button("搜索") {
                    applyKeyword()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(model.loading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.gray.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if model.hasLoaded, !model.loading {
                HStack {
                    Text("共 \(model.total) 条")
                    Spacer()
                    if model.totalPages > 1 {
                        Button {
                            reload(page: model.currentPage - 1)
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .disabled(model.currentPage <= 1)
                        .buttonStyle(.borderless)
                        .accessibilityLabel("上一页")

                        Text("第 \(model.currentPage) / \(model.totalPages) 页")

                        Button {
                            reload(page: model.currentPage + 1)
                        } label: {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(model.currentPage >= model.totalPages)
                        .buttonStyle(.borderless)
                        .accessibilityLabel("下一页")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var content: some View {
        if model.records.isEmpty {
            if model.loading || !model.hasLoaded {
                LoadingState("正在加载开课课程…")
            } else if let error = model.error {
                ErrorState(message: error) {
                    reload(page: 1)
                }
            } else {
                EmptyState(
                    "没有符合条件的课程",
                    systemImage: "book",
                    message: "可以调整学年学期、课程信息或高级筛选条件后重试"
                )
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(model.records) { record in
                        PortalRecordCard(record: record)
                    }
                    pager
                }
                .padding(12)
            }
            .refreshable {
                await model.load(app: app, page: model.currentPage)
            }
        }
    }

    private var pager: some View {
        HStack(spacing: 10) {
            Button {
                reload(page: model.currentPage - 1)
            } label: {
                Label("上一页", systemImage: "chevron.left")
            }
            .disabled(model.currentPage <= 1 || model.loading)

            Spacer()

            Text("第 \(model.currentPage) / \(model.totalPages) 页")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                reload(page: model.currentPage + 1)
            } label: {
                Label("下一页", systemImage: "chevron.right")
            }
            .disabled(model.currentPage >= model.totalPages || model.loading)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private func applyKeyword() {
        let value = keywordDraft.trimmed
        guard value != model.filters.keyword else { return }
        model.filters.keyword = value
        reload(page: 1)
    }

    private func reload(page: Int) {
        Task { @MainActor in
            await model.load(app: app, page: page)
        }
    }
}

@MainActor
struct CourseInfoAdvancedFilterSheet: View {
    @Binding var draft: CourseInfoAdvancedFilters
    let options: CourseInfoOptions
    let onApply: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(
        draft: Binding<CourseInfoAdvancedFilters>,
        options: CourseInfoOptions,
        onApply: @escaping () -> Void
    ) {
        self._draft = draft
        self.options = options
        self.onApply = onApply
    }

    private var majorLabel: String {
        options.majors.first(where: { $0.value == draft.major })?.label ?? "全部"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("院系与专业") {
                    FilterSelectRow(
                        title: "开课院系",
                        options: options.openUnits.withAll("全部"),
                        selected: $draft.openUnit
                    )
                    FilterSelectRow(
                        title: "上课院系",
                        options: options.studyUnits.withAll("全部"),
                        selected: $draft.studyUnit
                    )
                    FilterSelectRow(
                        title: "上课年级",
                        options: options.grades.withAll("全部"),
                        selected: $draft.grade
                    )
                    NavigationLink {
                        PortalOptionPickerView(
                            title: "上课专业",
                            options: options.majors,
                            selected: $draft.major
                        )
                    } label: {
                        HStack {
                            Text("上课专业")
                            Spacer()
                            Text(majorLabel)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Section("课程分类") {
                    FilterSelectRow(
                        title: "课程属性",
                        options: options.attributes.withAll("全部"),
                        selected: $draft.attribute
                    )
                    FilterSelectRow(
                        title: "课程性质",
                        options: options.natures.withAll("全部"),
                        selected: $draft.nature
                    )
                    Button("清空高级筛选") {
                        draft = CourseInfoAdvancedFilters()
                    }
                }

                Section {
                    Text("以上条件在点击“应用”后生效。上课专业可点击后在搜索框中快速筛选。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("高级筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") {
                        onApply()
                        dismiss()
                    }
                }
            }
        }
    }
}

@MainActor
struct FilterSelectRow: View {
    let title: String
    let options: [TermOption]
    @Binding var selected: String

    init(title: String, options: [TermOption], selected: Binding<String>) {
        self.title = title
        self.options = options
        self._selected = selected
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 4)
            OptionMenu(title: title, options: options, selected: selected) { selected = $0 }
        }
    }
}
