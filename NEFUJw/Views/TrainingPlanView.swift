import Foundation
import SwiftUI

@MainActor
struct TrainingPlanView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filters = TrainingPlanFilters()
    @State private var initialized = false
    @State private var pdfURL: URL?
    @State private var pdfPreview: TrainingPlanPDFPreviewRequest?

    var body: some View {
        VStack(spacing: 0) {
            filterArea
            notices
            content
        }
        .navigationTitle("培养方案")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.trainingPlanLoading {
                    ProgressView()
                } else {
                    Button {
                        Task { @MainActor in await refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新培养方案")
                }
            }
        }
        .task {
            if !initialized {
                filters = model.trainingPlanFilters
                initialized = true
            }
            await model.autoRefreshTrainingPlanIfNeeded()
        }
        .task(id: model.trainingPlan?.rows) {
            guard let data = model.trainingPlan, data.complete, !data.rows.isEmpty else {
                pdfURL = nil
                return
            }
            pdfURL = try? TrainingPlanPDFRenderer.writeFile(data: data)
        }
        .sheet(item: $pdfPreview) { request in
            TrainingPlanPDFPreviewScreen(url: request.url)
        }
    }

    private var filterArea: some View {
        VStack(spacing: 8) {
            HStack {
                OptionMenu(
                    title: "开课学期",
                    options: (model.trainingPlan?.terms ?? []).withAll("全部学期"),
                    selected: filters.kkxq,
                    disabled: model.trainingPlanLoading
                ) { value in
                    var next = filters
                    next.kkxq = value
                    filters = next
                    Task { @MainActor in await model.applyTrainingPlanFilters(next) }
                }
                Spacer()
            }
            .padding(.horizontal, 12)

            HStack(spacing: 8) {
                TextField("课程信息（课程名/编号）", text: $filters.kcxx)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        Task { @MainActor in await query() }
                    }
                Button {
                    Task { @MainActor in await query() }
                } label: {
                    if model.trainingPlanLoading {
                        ProgressView()
                    } else {
                        Text("查询")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.trainingPlanLoading)
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var notices: some View {
        if model.trainingPlanLoginExpired {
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
        if let error = model.trainingPlanError {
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
        if model.trainingPlanFromCache, !model.trainingPlanLoading {
            NoticeBanner(
                text: "当前显示本地缓存，点右上角刷新获取最新培养方案",
                systemImage: "internaldrive",
                tint: .blue
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if let data = model.trainingPlan {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    summary(data)
                    if !data.rows.isEmpty, data.complete {
                        exportCard
                    }
                    if data.rows.isEmpty {
                        EmptyState(
                            "暂无培养方案课程",
                            systemImage: "list.bullet.rectangle",
                            message: data.error.isEmpty ? "当前条件下暂无课程" : data.error
                        )
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(data.rows.indices, id: \.self) { index in
                                PlanCourseCardView(headers: data.headers, row: data.rows[index])
                            }
                        }
                    }
                }
                .padding(12)
            }
            .refreshable { await refresh() }
        } else if model.trainingPlanLoading {
            LoadingState("正在加载培养方案…")
        } else if let error = model.trainingPlanError {
            ScrollView {
                ErrorState(message: error) {
                    Task { @MainActor in await refresh() }
                }
            }
            .refreshable { await refresh() }
        } else {
            ScrollView {
                EmptyState(
                    "暂无培养方案",
                    systemImage: "list.bullet.rectangle",
                    message: "登录后下拉刷新，或在工具页网页版查看"
                )
            }
            .refreshable { await refresh() }
        }
    }

    private func summary(_ data: TrainingPlanData) -> some View {
        let required = requiredCount(data)
        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
            spacing: 8
        ) {
            StatCardView(label: "课程数", value: "\(data.rows.count)")
            StatCardView(label: "总学分", value: formatNumber(data.totalCredits))
            StatCardView(label: "总学时", value: "\(data.totalHours)")
            StatCardView(label: "必修课程", value: "\(required)")
        }
    }

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc.richtext")
                    .foregroundStyle(.tint)
                Text("培养方案预览与下载")
                    .font(.headline)
            }

            Text("以当前列表生成 PDF，可先预览，再通过分享保存到“文件”。")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button {
                    if let pdfURL {
                        pdfPreview = TrainingPlanPDFPreviewRequest(url: pdfURL)
                    }
                } label: {
                    Label("预览 PDF", systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(.bordered)
                .disabled(pdfURL == nil)

                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("下载 PDF", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {} label: {
                        Label("下载 PDF", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(true)
                }
            }

            NavigationLink {
                WebToolView(
                    title: "网页版培养方案",
                    path: WebSession.trainingPlanPath,
                    autoLandscape: true
                )
            } label: {
                Label("在网页版教务系统中查看", systemImage: "safari")
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func requiredCount(_ data: TrainingPlanData) -> Int {
        guard let index = data.headers.firstIndex(where: { $0.contains("课程属性") }) else { return 0 }
        return data.rows.filter { ($0[safe: index] ?? "").contains("必修") }.count
    }

    private func formatNumber(_ value: Double) -> String {
        if value == value.rounded() {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }

    private func query() async {
        await model.applyTrainingPlanFilters(filters)
    }

    private func refresh() async {
        await model.loadTrainingPlan(filters: model.trainingPlanFilters, silent: false)
    }
}

@MainActor
struct PlanCourseCardView: View {
    let headers: [String]
    let row: [String]

    private let shownHeaders = [
        "开课学期", "课程编号", "开课单位", "总学时", "考核方式",
        "课程性质", "课程属性", "考试"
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
        let credit = value("学分")
        let rows = details
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if !credit.isEmpty {
                    Text("\(credit) 学分")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.tint)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(rows.indices, id: \.self) { index in
                    InfoRow(label: rows[index].0, value: rows[index].1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}
