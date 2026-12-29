import Foundation
import SwiftUI

struct OfficialPlanItem: Identifiable, Hashable {
    let id: String
    let year: String
    let department: String
}

@MainActor
final class OfficialPlanPreviewModel: ObservableObject {
    @Published var plans: [OfficialPlanItem] = []
    @Published var selectedDepartment = ""
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?
    @Published var loginExpired = false
    @Published var pdfError: String?
    private var pdfCache: [String: URL] = [:]

    var departments: [TermOption] {
        var seen = Set<String>()
        var result: [TermOption] = []
        for plan in plans {
            guard !plan.department.isEmpty, !seen.contains(plan.department) else { continue }
            seen.insert(plan.department)
            result.append(TermOption(value: plan.department, label: plan.department))
        }
        return result.sorted {
            $0.label.localizedCompare($1.label) == .orderedAscending
        }
    }

    var filteredPlans: [OfficialPlanItem] {
        if selectedDepartment.isEmpty { return plans }
        return plans.filter { $0.department == selectedDepartment }
    }

    func load(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        pdfError = nil
        loginExpired = false
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }

        var components = URLComponents(string: WebSession.base + "/jsxsd/pyfa/pyfapdf_list")
        components?.queryItems = [
            URLQueryItem(name: "pageNum", value: "1"),
            URLQueryItem(name: "pageSize", value: "100")
        ]
        guard let apiURL = components?.url,
              let response = await app.session.fetchText(url: apiURL, base: WebSession.planPreviewURL) else {
            error = "培养方案列表加载失败，请检查网络后重试"
            return
        }
        if response.isLogin {
            app.loggedIn = false
            app.sessionExpired = true
            loginExpired = true
            error = "登录会话已失效，请重新登录"
            return
        }
        guard response.status == 200,
              let root = Parser.object(response.text),
              let rawItems = (root["data"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else {
            error = response.error.isEmpty ? "培养方案列表解析失败" : response.error
            return
        }
        let loaded = rawItems.compactMap { item -> OfficialPlanItem? in
            let id = Parser.string(item["pyfapdfid"])
            guard !id.isEmpty else { return nil }
            return OfficialPlanItem(
                id: id,
                year: Parser.string(item["nj"]),
                department: Parser.string(item["yxmc"])
            )
        }
        plans = loaded
        if !selectedDepartment.isEmpty, !loaded.contains(where: { $0.department == selectedDepartment }) {
            selectedDepartment = ""
        }
    }

    /// 官方预览接口返回 PDF；系统页面本身不提供下载入口，因此只保存为本地预览文件。
    func previewURL(for plan: OfficialPlanItem, app: AppModel) async -> URL? {
        pdfError = nil
        if let cached = pdfCache[plan.id], FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        guard await app.prepareRequest() else {
            pdfError = "请先登录教务系统"
            return nil
        }
        var components = URLComponents(string: WebSession.base + "/jsxsd/pyfa/pyfapdf_yl")
        components?.queryItems = [URLQueryItem(name: "id", value: plan.id)]
        guard let pdfURL = components?.url,
              let data = await app.session.download(url: pdfURL, base: WebSession.planPreviewURL),
              !data.isEmpty else {
            pdfError = "官方培养方案 PDF 加载失败，请稍后重试"
            return nil
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NEFUJwPortalPlanPreview", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appendingPathComponent("official_plan_\(plan.id).pdf")
            try data.write(to: file, options: .atomic)
            pdfCache[plan.id] = file
            return file
        } catch {
            pdfError = "培养方案 PDF 保存失败"
            return nil
        }
    }
}

@MainActor
struct OfficialPlanPreviewView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = OfficialPlanPreviewModel()
    @State private var preview: TrainingPlanPDFPreviewRequest?
    @State private var loadingPlanID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header

                if model.loginExpired {
                    NoticeBanner(
                        text: "登录会话已失效，重新登录后可刷新官方培养方案",
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        tint: .orange,
                        actionTitle: "重试",
                        action: { retryLoad() }
                    )
                }

                if model.plans.isEmpty {
                    if model.loading || !model.hasLoaded {
                        LoadingState("正在加载官方培养方案…")
                    } else if let error = model.error {
                        ErrorState(message: error) { retryLoad() }
                    } else {
                        EmptyState(
                            "暂无官方培养方案",
                            systemImage: "doc.richtext",
                            message: "当前年级暂时没有可预览的培养方案"
                        )
                    }
                } else {
                    if let error = model.error {
                        NoticeBanner(
                            text: error,
                            systemImage: "exclamationmark.triangle",
                            tint: .orange,
                            actionTitle: "重试",
                            action: { retryLoad() }
                        )
                    }
                    if let pdfError = model.pdfError {
                        NoticeBanner(
                            text: pdfError,
                            systemImage: "exclamationmark.triangle",
                            tint: .orange
                        )
                    }

                    OptionMenu(
                        title: "上课院系",
                        options: model.departments.withAll("全部院系"),
                        selected: model.selectedDepartment,
                        disabled: model.loading
                    ) { value in
                        model.selectedDepartment = value
                    }

                    if model.filteredPlans.isEmpty {
                        EmptyState(
                            "暂无培养方案",
                            systemImage: "doc.richtext",
                            message: "当前院系没有可预览的培养方案"
                        )
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(model.filteredPlans) { plan in
                                planRow(plan)
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
        .navigationTitle("培养方案预览")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.loading {
                    ProgressView()
                } else {
                    Button {
                        retryLoad()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新培养方案列表")
                }
            }
        }
        .task {
            await model.load(app: app)
        }
        .refreshable {
            await model.load(app: app)
        }
        .sheet(item: $preview) { request in
            TrainingPlanPDFPreviewScreen(url: request.url, allowsSharing: false)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "doc.richtext")
                    .foregroundStyle(.tint)
                Text("教务系统 · 培养方案预览")
                    .font(.headline)
            }
            Text("官方培养方案 PDF 列表，按当前上课年级与院系筛选。教务系统仅提供在线预览，本页同样不提供下载。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func planRow(_ plan: OfficialPlanItem) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "doc.richtext")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 34, height: 34)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 3) {
                Text(plan.department.isEmpty ? "未命名院系" : plan.department)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                Text("上课年级 \(plan.year.isEmpty ? "—" : plan.year)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            if loadingPlanID == plan.id {
                ProgressView()
            } else {
                Button("预览") {
                    openPreview(plan)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(loadingPlanID != nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func retryLoad() {
        Task { @MainActor in
            await model.load(app: app)
        }
    }

    private func openPreview(_ plan: OfficialPlanItem) {
        guard loadingPlanID == nil else { return }
        model.pdfError = nil
        loadingPlanID = plan.id
        Task { @MainActor in
            let url = await model.previewURL(for: plan, app: app)
            loadingPlanID = nil
            if let url {
                preview = TrainingPlanPDFPreviewRequest(url: url)
            }
        }
    }
}
