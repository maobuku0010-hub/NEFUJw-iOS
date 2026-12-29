import SwiftUI

struct GradeDetailRequest: Identifiable {
    let id: String
    let courseName: String
}

@MainActor
struct GradeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var detailRequest: GradeDetailRequest?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar
                notices
                content
            }
            .navigationTitle("成绩")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if model.gradeLoading {
                        ProgressView()
                    } else {
                        Button {
                            Task { @MainActor in await reload() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新成绩")
                    }
                }
            }
            .task {
                if model.gradeTerm.isEmpty {
                    let term = model.homeTerm.isEmpty ? model.ttTerm : model.homeTerm
                    if !term.isEmpty { model.gradeTerm = term }
                }
                await model.autoRefreshGradeIfNeeded()
            }
            .sheet(item: $detailRequest) { request in
                GradeDetailSheet(request: request)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                OptionMenu(
                    title: "学期",
                    options: model.grade?.terms ?? [],
                    selected: model.gradeTerm,
                    disabled: model.gradeLoading
                ) { value in
                    Task { @MainActor in
                        await model.loadGrades(
                            term: value,
                            kind: model.gradeKind.isEmpty ? nil : model.gradeKind
                        )
                    }
                }

                OptionMenu(
                    title: "考试性质",
                    options: (model.grade?.kinds ?? []).withAll("全部"),
                    selected: model.gradeKind,
                    disabled: model.gradeLoading
                ) { value in
                    Task { @MainActor in
                        await model.loadGrades(
                            term: model.gradeTerm.isEmpty ? nil : model.gradeTerm,
                            kind: value
                        )
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var notices: some View {
        if model.gradeLoginExpired {
            NoticeBanner(
                text: "登录会话已失效，刷新时会尝试自动重新登录",
                systemImage: "person.crop.circle.badge.exclamationmark",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await reload() }
                }
            )
        }
        if let error = model.gradeError {
            NoticeBanner(
                text: error,
                systemImage: "exclamationmark.triangle",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await reload() }
                }
            )
        }
        if model.gradeFromCache, !model.gradeLoading {
            NoticeBanner(
                text: "当前显示本地缓存，下拉刷新获取最新成绩",
                systemImage: "internaldrive",
                tint: .blue
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if let grade = model.grade {
            if grade.rows.isEmpty {
                ScrollView {
                    EmptyState(
                        "暂无成绩记录",
                        systemImage: "chart.bar.doc.horizontal",
                        message: "当前条件下暂无成绩，可切换学期后刷新"
                    )
                }
                .refreshable { await reload() }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(grade.rows.indices, id: \.self) { index in
                            GradeCardView(
                                headers: grade.headers,
                                row: grade.rows[index],
                                detailId: grade.detailIds[safe: index],
                                onViewDetail: { id, name in
                                    detailRequest = GradeDetailRequest(id: id, courseName: name)
                                }
                            )
                        }
                    }
                    .padding(12)
                }
                .refreshable { await reload() }
            }
        } else if model.gradeLoading {
            LoadingState("正在加载成绩…")
        } else if let error = model.gradeError {
            ScrollView {
                ErrorState(message: error) {
                    Task { @MainActor in await reload() }
                }
            }
            .refreshable { await reload() }
        } else {
            ScrollView {
                EmptyState(
                    "暂无成绩",
                    systemImage: "chart.bar.doc.horizontal",
                    message: "登录后下拉刷新，或先在设置页保存账号"
                )
            }
            .refreshable { await reload() }
        }
    }

    private func reload() async {
        await model.loadGrades(
            term: model.gradeTerm.isEmpty ? nil : model.gradeTerm,
            kind: model.gradeKind.isEmpty ? nil : model.gradeKind
        )
    }
}

@MainActor
struct GradeCardView: View {
    let headers: [String]
    let row: [String]
    let detailId: String?
    let onViewDetail: (String, String) -> Void

    private var courseName: String {
        guard let index = headers.firstIndex(where: { $0.contains("课程名称") }) else { return "" }
        return row[safe: index] ?? ""
    }

    private var fields: [(String, String)] {
        var result: [(String, String)] = []
        for (index, header) in headers.enumerated() {
            if header.contains("课程名称") { continue }
            let cell = row[safe: index] ?? ""
            if !cell.isEmpty {
                result.append((header, cell))
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(courseName)
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(fields.indices, id: \.self) { index in
                    InfoRow(label: fields[index].0, value: fields[index].1)
                }
            }
            if let detailId, !detailId.isEmpty {
                Button {
                    onViewDetail(detailId, courseName)
                } label: {
                    HStack(spacing: 4) {
                        Text("查看成绩详情")
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                    }
                    .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.borderless)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

@MainActor
struct GradeDetailSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let request: GradeDetailRequest

    @State private var detail: GradeDetail?
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    LoadingState("正在加载成绩详情…")
                } else if failed {
                    ScrollView {
                        ErrorState(message: "成绩详情加载失败") {
                            Task { @MainActor in await load() }
                        }
                    }
                } else if let detail, detail.ok {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if !detail.total.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("总成绩")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(detail.total)
                                        .font(.title2.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cardBackground()
                            }
                            if !detail.items.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("分项成绩")
                                        .font(.headline)
                                    ForEach(detail.items.indices, id: \.self) { index in
                                        Text(detail.items[index])
                                            .font(.subheadline)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cardBackground()
                            }
                            if !detail.note.isEmpty {
                                Text(detail.note)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                    }
                } else {
                    ScrollView {
                        EmptyState(
                            "暂无成绩详情",
                            systemImage: "doc.text.magnifyingglass",
                            message: "可在工具页网页版查看完整成绩信息"
                        )
                    }
                }
            }
            .navigationTitle(request.courseName.isEmpty ? "成绩详情" : request.courseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { @MainActor in await load() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新成绩详情")
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        loading = true
        failed = false
        let result = await model.fetchGradeDetail(id: request.id)
        detail = result
        loading = false
        failed = result == nil
    }
}
