import SwiftUI

@MainActor
struct LegacyTimetableView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = LegacyTimetableViewModel()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                introCard

                if model.metaLoading && !model.metaLoaded {
                    LoadingState("正在加载课表查询选项…")
                } else if let error = model.metaError, model.termOptions.isEmpty {
                    ErrorState(message: error) {
                        reloadMetadata()
                    }
                } else {
                    typeCard
                    entityCard
                    filterCard

                    if model.loginExpired {
                        NoticeBanner(
                            text: "登录会话已失效，请重新登录后重试",
                            systemImage: "person.crop.circle.badge.exclamationmark",
                            tint: .orange
                        )
                    }

                    queryButton
                    resultsSection
                }
            }
            .padding(12)
        }
        .navigationTitle("各类课表查询")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .task {
            await model.loadMetadata(app: app)
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "tablecells")
                    .foregroundStyle(.tint)
                Text("旧版教务课表查询")
                    .font(.headline)
            }
            Text("支持按行政班级、教师、教室、课程、学生、专业以及按时间查询课表，结果按星期和节次整理。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if model.modeOptions.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("按时间查询")
                            .font(.subheadline.weight(.medium))
                        Text(model.metaLoading ? "正在加载可选条件…" : "加载条件后可用")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                }
                .opacity(0.7)
            } else {
                NavigationLink {
                    LegacyTimeQueryView(modeOptions: model.modeOptions)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "clock")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("按时间查询")
                                .font(.subheadline.weight(.medium))
                            Text("原生按星期/节次查询，高级筛选可在页面内打开旧版网页版")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("按时间查询课表")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var typeCard: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("查询类型")
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            OptionMenu(
                title: "查询类型",
                options: model.kindOptions,
                selected: model.kind.rawValue,
                disabled: model.loading || model.searchLoading
            ) { value in
                if let newKind = LegacyTimetableKind(rawValue: value) {
                    model.setKind(newKind)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var entityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("查询对象")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 8) {
                TextField(model.kind.searchPlaceholder, text: $model.keyword)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .disabled(model.loading || model.searchLoading)
                    .onSubmit {
                        startSearch()
                    }

                Button {
                    startSearch()
                } label: {
                    Group {
                        if model.searchLoading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("搜索")
                        }
                    }
                    .frame(minWidth: 46)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.keyword.trimmed.isEmpty || model.loading || model.searchLoading)
                .accessibilityLabel("搜索查询对象")
            }

            if let searchError = model.searchError {
                NoticeBanner(
                    text: searchError,
                    systemImage: "exclamationmark.triangle",
                    tint: .orange
                )
            }

            if let selected = model.selectedCandidate {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selected.name)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.leading)
                        if !selected.detail.isEmpty {
                            Text(selected.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Button("重选") {
                        model.clearSelection()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
                    .accessibilityLabel("清除已选查询对象")
                }
                .padding(10)
                .background(Color.accentColor.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if !model.candidates.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("找到 \(model.candidates.count) 个结果，请选择具体对象")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ForEach(model.candidates) { candidate in
                        Button {
                            model.select(candidate)
                        } label: {
                            HStack(alignment: .center, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    if !candidate.detail.isEmpty {
                                        Text(candidate.detail)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(Color.gray.opacity(0.09))
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Text("输入关键字搜索后，从结果中选择一个具体对象。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("查询条件")
                .font(.subheadline.weight(.semibold))

            HStack {
                Text("学期")
                    .font(.subheadline)
                Spacer(minLength: 8)
                OptionMenu(
                    title: "学期",
                    options: model.termOptions,
                    selected: model.selectedTerm,
                    disabled: model.loading || model.metaLoading
                ) { value in
                    model.selectedTerm = value
                }
            }

            Divider()

            HStack {
                Text("时间模式")
                    .font(.subheadline)
                Spacer(minLength: 8)
                OptionMenu(
                    title: "时间模式",
                    options: model.modeOptions,
                    selected: model.selectedMode,
                    disabled: model.loading || model.metaLoading
                ) { value in
                    model.selectedMode = value
                }
            }

            Divider()

            HStack {
                Text("起始周")
                    .font(.subheadline)
                Spacer(minLength: 8)
                OptionMenu(
                    title: "起始周",
                    options: model.weekOptions,
                    selected: model.weekStart,
                    disabled: model.loading
                ) { value in
                    model.weekStart = value
                }
            }

            Divider()

            HStack {
                Text("结束周")
                    .font(.subheadline)
                Spacer(minLength: 8)
                OptionMenu(
                    title: "结束周",
                    options: model.weekOptions,
                    selected: model.weekEnd,
                    disabled: model.loading
                ) { value in
                    model.weekEnd = value
                }
            }

            Text("不选周次表示查询全部周次；选择后按起止周筛选。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var queryButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                startQuery()
            } label: {
                HStack(spacing: 8) {
                    if model.loading {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(model.loading ? "正在查询课表…" : "查询课表")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.canQuery)
            .accessibilityLabel("查询课表")

            if model.selectedCandidate == nil {
                Text("请先搜索并选择查询对象。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if model.loading {
            LoadingState("正在查询课表…")
        } else if let error = model.error {
            ErrorState(message: error) {
                startQuery()
            }
        } else if model.hasQueried {
            if model.rows.isEmpty {
                EmptyState(
                    "未查询到相关课表",
                    systemImage: "tablecells",
                    message: "当前查询条件下没有排课数据，可尝试更换时间模式、学期或周次。"
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    resultsHeader
                    if let notice = model.resultNotice {
                        NoticeBanner(
                            text: notice,
                            systemImage: "info.circle",
                            tint: .blue
                        )
                    }
                    ForEach(model.daySections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(section.title)
                                    .font(.subheadline.weight(.semibold))
                                Text("\(section.rows.count) 条")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 2)

                            ForEach(section.rows) { row in
                                LegacyTimetableCourseCard(row: row)
                            }
                        }
                    }
                }
            }
        } else {
            Text("选择查询对象并点击“查询课表”，结果会按星期和节次显示在这里。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
                .padding(.top, 2)
        }
    }

    private var resultsHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("查询结果")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text("共 \(model.totalCount) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let kind = model.resultKind {
                Text("\(kind.title) · \(model.resultTerm) · \(modeLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    private var modeLabel: String {
        model.modeOptions.first(where: { $0.value == model.resultMode })?.label ?? model.resultMode
    }

    private func reloadMetadata() {
        Task { @MainActor in
            await model.loadMetadata(app: app)
        }
    }

    private func startSearch() {
        Task { @MainActor in
            await model.search(app: app)
        }
    }

    private func startQuery() {
        Task { @MainActor in
            await model.query(app: app)
        }
    }
}

@MainActor
struct LegacyTimetableCourseCard: View {
    let row: LegacyTimetableRow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                if !row.timeLabel.isEmpty {
                    Text(row.timeLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                }
                Spacer(minLength: 4)
                if !row.weekLabel.isEmpty {
                    Text(row.weekLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(row.courseName.isEmpty ? "未命名课程" : row.courseName)
                .font(.headline)
                .multilineTextAlignment(.leading)

            if !row.infoRows.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(row.infoRows.indices, id: \.self) { index in
                        InfoRow(
                            label: row.infoRows[index].label,
                            value: row.infoRows[index].value
                        )
                    }
                }
            }

            if !row.footnote.isEmpty {
                Text(row.footnote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}
