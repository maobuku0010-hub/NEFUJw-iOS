import SwiftUI

struct ScoreDetailRequest: Identifiable {
    let id = UUID()
    let ref: CourseScoreRef
}

@MainActor
struct CourseScoreView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filters = CourseScoreFilters()
    @State private var initialized = false
    @State private var detailRequest: ScoreDetailRequest?

    var body: some View {
        VStack(spacing: 0) {
            filterArea
            notices
            content
        }
        .navigationTitle("课程成绩查询")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.courseScoreLoading {
                    ProgressView()
                } else {
                    Button {
                        Task { @MainActor in await refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新课程成绩")
                }
            }
        }
        .task {
            if !initialized {
                filters = model.courseScoreFilters
                initialized = true
            }
            await model.autoRefreshCourseScoreIfNeeded()
        }
        .sheet(item: $detailRequest) { request in
            ScoreDetailSheet(ref: request.ref)
        }
    }

    private var filterArea: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    OptionMenu(
                        title: "专业类型",
                        options: model.courseScore?.zytypes ?? [],
                        selected: filters.zytype,
                        disabled: model.courseScoreLoading
                    ) { value in applyChange { $0.zytype = value } }

                    OptionMenu(
                        title: "开课时间",
                        options: (model.courseScore?.terms ?? []).withAll("全部学期"),
                        selected: filters.kksj,
                        disabled: model.courseScoreLoading
                    ) { value in applyChange { $0.kksj = value } }

                    OptionMenu(
                        title: "课程性质",
                        options: (model.courseScore?.kcxzs ?? []).withAll("全部"),
                        selected: filters.kcxz,
                        disabled: model.courseScoreLoading
                    ) { value in applyChange { $0.kcxz = value } }

                    OptionMenu(
                        title: "课程属性",
                        options: (model.courseScore?.kcsxs ?? []).withAll("全部"),
                        selected: filters.kcsx,
                        disabled: model.courseScoreLoading
                    ) { value in applyChange { $0.kcsx = value } }

                    OptionMenu(
                        title: "显示方式",
                        options: model.courseScore?.xsfs ?? [],
                        selected: filters.xsfs,
                        disabled: model.courseScoreLoading
                    ) { value in applyChange { $0.xsfs = value } }
                }
                .padding(.horizontal, 12)
            }

            HStack(spacing: 8) {
                TextField("课程名称", text: $filters.kcmc)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        Task { @MainActor in await query() }
                    }
                Button {
                    Task { @MainActor in await query() }
                } label: {
                    if model.courseScoreLoading {
                        ProgressView()
                    } else {
                        Text("查询")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.courseScoreLoading)
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var notices: some View {
        if model.courseScoreLoginExpired {
            NoticeBanner(
                text: "登录会话已失效，刷新时会尝试自动重新登录",
                systemImage: "person.crop.circle.badge.exclamationmark",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await refresh() }
                }
            )
        }
        if let error = model.courseScoreError {
            NoticeBanner(
                text: error,
                systemImage: "exclamationmark.triangle",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await refresh() }
                }
            )
        }
        if model.courseScoreFromCache, !model.courseScoreLoading {
            NoticeBanner(
                text: "当前显示本地缓存，点右上角刷新获取最新成绩",
                systemImage: "internaldrive",
                tint: .blue
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if let data = model.courseScore {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    statsBar(data)
                    if data.rows.isEmpty {
                        EmptyState(
                            "暂无成绩记录",
                            systemImage: "chart.bar.doc.horizontal",
                            message: data.error.isEmpty ? "当前条件下暂无成绩" : data.error
                        )
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(data.rows.indices, id: \.self) { index in
                                let ref = data.refs[safe: index]
                                ScoreCardView(
                                    headers: data.headers,
                                    row: data.rows[index],
                                    hasDetail: ref.map { !$0.xs0101id.isEmpty || !$0.jx0404id.isEmpty } ?? false
                                ) {
                                    if let ref, !ref.xs0101id.isEmpty || !ref.jx0404id.isEmpty {
                                        detailRequest = ScoreDetailRequest(ref: ref)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(12)
            }
            .refreshable { await refresh() }
        } else if model.courseScoreLoading {
            LoadingState("正在加载课程成绩…")
        } else if let error = model.courseScoreError {
            ScrollView {
                ErrorState(message: error) {
                    Task { @MainActor in await refresh() }
                }
            }
            .refreshable { await refresh() }
        } else {
            ScrollView {
                EmptyState(
                    "暂无课程成绩",
                    systemImage: "star",
                    message: "登录后下拉刷新，或在工具页网页版查看"
                )
            }
            .refreshable { await refresh() }
        }
    }

    private func statsBar(_ data: CourseScoreData) -> some View {
        let items: [(String, CourseScoreStat)] = [
            ("平均学分绩点", data.stats.pjxfjd),
            ("加权平均成绩", data.stats.jqpjf),
            ("必修加权平均", data.stats.bxjqpjf),
            ("算术平均成绩", data.stats.sspjf)
        ]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { index in
                    let item = items[index]
                    StatCardView(
                        label: item.0,
                        value: item.1.value,
                        detail: item.1.rank.isEmpty ? "" : "专业排名 \(item.1.rank)"
                    )
                }
            }
        }
    }

    private func query() async {
        await model.applyCourseScoreFilters(filters)
    }

    private func applyChange(_ change: (inout CourseScoreFilters) -> Void) {
        var next = filters
        change(&next)
        filters = next
        Task { @MainActor in await model.applyCourseScoreFilters(next) }
    }

    private func refresh() async {
        await model.loadCourseScores(filters: model.courseScoreFilters, silent: false)
    }
}

@MainActor
struct ScoreCardView: View {
    let headers: [String]
    let row: [String]
    let hasDetail: Bool
    let action: () -> Void

    private let shownHeaders = [
        "开课学期", "课程编号", "开课单位", "学分", "总学时", "绩点",
        "考核方式", "考试性质", "课程属性", "课程性质", "通选课类别"
    ]

    private func value(_ headerName: String) -> String {
        guard let index = headers.firstIndex(where: { $0 == headerName }) else { return "" }
        return row[safe: index] ?? ""
    }

    private var details: [(String, String)] {
        var result: [(String, String)] = []
        for header in shownHeaders {
            let cell = value(header)
            if !cell.isEmpty {
                result.append((header, cell))
            }
        }
        return result
    }

    var body: some View {
        let name = value("课程名称")
        let score = value("成绩")
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Text(score.isEmpty ? "—" : score)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            let rows = details
            VStack(alignment: .leading, spacing: 4) {
                ForEach(rows.indices, id: \.self) { index in
                    InfoRow(label: rows[index].0, value: rows[index].1)
                }
            }
            if hasDetail {
                HStack(spacing: 4) {
                    Text("查看成绩详情")
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.tint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .contentShape(Rectangle())
        .onTapGesture {
            if hasDetail { action() }
        }
    }
}

@MainActor
struct ScoreDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = WebController()
    let ref: CourseScoreRef

    var body: some View {
        NavigationStack {
            WebViewContainer(controller: controller, url: WebSession.scoreDetailURL(ref: ref))
                .navigationTitle("成绩详情")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            controller.reload()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
        }
    }
}
