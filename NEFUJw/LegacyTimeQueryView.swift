import SwiftUI

@MainActor
struct LegacyTimeQueryView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.openURL) private var openURL
    @StateObject private var model: LegacyTimeQueryViewModel

    init(modeOptions: [TermOption] = []) {
        _model = StateObject(wrappedValue: LegacyTimeQueryViewModel(modeOptions: modeOptions))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                header

                if model.metaLoading && !model.metaLoaded {
                    LoadingState("正在加载按时间查询选项…")
                } else if let error = model.metaError, model.termOptions.isEmpty {
                    ErrorState(message: error) {
                        reloadMetadata()
                    }
                } else {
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
                    advancedSection
                }
            }
            .padding(12)
        }
        .navigationTitle("按时间查询课表")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .task {
            await model.loadMetadata(app: app)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .foregroundStyle(.tint)
                Text("按时间查询课表")
                    .font(.headline)
            }
            Text("按学期、周次、星期和节次查询上课安排，结果按星期与节次整理。星期、节次可留空表示全部；查询范围较大时建议指定具体条件。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("查询条件")
                .font(.subheadline.weight(.semibold))

            menuRow(
                "学期",
                options: model.termOptions,
                selected: model.selectedTerm,
                disabled: model.loading || model.metaLoading
            ) { model.selectedTerm = $0 }

            Divider()

            menuRow(
                "时间模式",
                options: model.modeOptions,
                selected: model.selectedMode,
                disabled: model.loading || model.metaLoading
            ) { model.selectedMode = $0 }

            Divider()

            menuRow(
                "起始周",
                options: model.weekOptions,
                selected: model.weekStart,
                disabled: model.loading
            ) { model.weekStart = $0 }

            menuRow(
                "结束周",
                options: model.weekOptions,
                selected: model.weekEnd,
                disabled: model.loading
            ) { model.weekEnd = $0 }

            Divider()

            menuRow(
                "起始星期",
                options: model.weekdayOptions,
                selected: model.weekdayStart,
                disabled: model.loading
            ) { model.weekdayStart = $0 }

            menuRow(
                "结束星期",
                options: model.weekdayOptions,
                selected: model.weekdayEnd,
                disabled: model.loading
            ) { model.weekdayEnd = $0 }

            Divider()

            menuRow(
                "起始节次",
                options: model.periodOptions,
                selected: model.periodStart,
                disabled: model.loading
            ) { model.periodStart = $0 }

            menuRow(
                "结束节次",
                options: model.periodOptions,
                selected: model.periodEnd,
                disabled: model.loading
            ) { model.periodEnd = $0 }

            Divider()

            Text("课程名称")
                .font(.subheadline)
            TextField("可选，输入课程名称关键字", text: $model.courseName)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .disabled(model.loading)
                .onSubmit {
                    startQuery()
                }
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
            .accessibilityLabel("按时间查询课表")
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if model.loading {
            LoadingState("正在按时间查询课表…")
        } else if let error = model.error {
            ErrorState(message: error) {
                startQuery()
            }
        } else if model.hasQueried {
            if model.rows.isEmpty {
                EmptyState(
                    "未查询到相关课表",
                    systemImage: "clock",
                    message: "当前时间条件下没有排课数据，可放宽周次、星期或节次范围后重试。"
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
            Text("设置查询条件并点击“查询课表”，结果会按星期和节次显示在这里。")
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

            Text("\(model.resultTerm) · \(model.modeLabel)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(scopeLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("更多筛选条件")
                .font(.subheadline.weight(.semibold))
            Text("院系、专业、教室、教学楼等高级筛选仍可在旧版按时间查询页面完成；旧版页面将在系统浏览器中打开。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = advancedURL {
                    openURL(url)
                }
            } label: {
                Label("打开旧版按时间查询", systemImage: "arrow.up.right.square")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(advancedURL == nil)
            .accessibilityLabel("打开旧版按时间查询网页版")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var advancedURL: URL? {
        guard !model.selectedMode.isEmpty else { return nil }
        guard var components = URLComponents(string: WebSession.base + "/tkglAction.do") else {
            return nil
        }
        var items = [
            URLQueryItem(name: "method", value: "tzkb"),
            URLQueryItem(name: "first", value: "yes"),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "findType", value: "cx"),
            URLQueryItem(name: "nologin", value: "0"),
            URLQueryItem(name: "kbjcmsid", value: model.selectedMode)
        ]
        if !model.selectedTerm.isEmpty {
            items.append(URLQueryItem(name: "xnxqh", value: model.selectedTerm))
        }
        components.queryItems = items
        return components.url
    }

    private var scopeLabel: String {
        var parts: [String] = []
        if !model.resultCourseName.isEmpty {
            parts.append("课程 \(model.resultCourseName)")
        }
        parts.append(weekRangeLabel)
        parts.append(weekdayRangeLabel)
        parts.append(periodRangeLabel)
        return parts.joined(separator: " · ")
    }

    private var weekRangeLabel: String {
        let start = model.resultWeekStart
        let end = model.resultWeekEnd
        if start.isEmpty && end.isEmpty { return "全部周次" }
        if !start.isEmpty && !end.isEmpty { return "第\(start)-\(end)周" }
        if !start.isEmpty { return "第\(start)周起" }
        return "至第\(end)周"
    }

    private var weekdayRangeLabel: String {
        rangeLabel(
            start: model.resultWeekdayStart,
            end: model.resultWeekdayEnd,
            all: "全部星期",
            options: model.weekdayOptions
        )
    }

    private var periodRangeLabel: String {
        rangeLabel(
            start: model.resultPeriodStart,
            end: model.resultPeriodEnd,
            all: "全部节次",
            options: model.periodOptions
        )
    }

    private func rangeLabel(
        start: String,
        end: String,
        all: String,
        options: [TermOption]
    ) -> String {
        if start.isEmpty && end.isEmpty { return all }
        let startText = options.first(where: { $0.value == start })?.label ?? start
        let endText = options.first(where: { $0.value == end })?.label ?? end
        if !start.isEmpty && !end.isEmpty {
            return "\(startText) 至 \(endText)"
        }
        if !start.isEmpty { return "\(startText) 起" }
        return "至 \(endText)"
    }

    private func menuRow(
        _ title: String,
        options: [TermOption],
        selected: String,
        disabled: Bool,
        onChange: @escaping (String) -> Void
    ) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer(minLength: 8)
            OptionMenu(
                title: title,
                options: options,
                selected: selected,
                disabled: disabled
            ) { value in
                onChange(value)
            }
        }
    }

    private func reloadMetadata() {
        Task { @MainActor in
            await model.loadMetadata(app: app)
        }
    }

    private func startQuery() {
        Task { @MainActor in
            await model.query(app: app)
        }
    }
}
