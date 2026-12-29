import Combine
import SwiftUI
import UIKit
import WebKit

@MainActor
struct ToolsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("教务功能") {
                    NavigationLink {
                        WebToolView(
                            title: "网页版教务系统",
                            path: WebSession.homePath,
                            autoLandscape: true
                        )
                    } label: {
                        ToolRow(icon: "house", title: "网页版教务系统", subtitle: "在应用内访问完整教务系统")
                    }

                    NavigationLink {
                        CourseScoreView()
                    } label: {
                        ToolRow(icon: "star", title: "课程成绩查询", subtitle: "按课程筛选成绩与绩点")
                    }

                    NavigationLink {
                        TrainingPlanView()
                    } label: {
                        ToolRow(icon: "list.bullet.rectangle", title: "培养方案", subtitle: "查看专业培养方案与汇总")
                    }

                    NavigationLink {
                        WebToolView(title: "学生选课中心", path: WebSession.selectCenterPath)
                    } label: {
                        ToolRow(icon: "square.and.pencil", title: "学生选课中心", subtitle: "查看选课轮次并进入选课")
                    }

                    NavigationLink {
                        WebToolView(title: "教室使用情况", path: WebSession.classroomPath)
                    } label: {
                        ToolRow(icon: "mappin.and.ellipse", title: "教室使用情况", subtitle: "按周次或日期查询教室空闲与占用")
                    }
                }

                Section {
                    Text("网页功能使用应用内浏览器打开教务官方页面；课程成绩与培养方案为原生页面，数据同样来自教务页面本身。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("抢课助手默认关闭，需在设置中同意免责声明后开启；仅用于技术学习交流，请遵守学校教务系统的使用规定。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("说明")
                }
            }
            .navigationTitle("工具")
        }
    }
}

@MainActor
struct ToolRow: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 应用内网页

@MainActor
struct WebToolView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = WebController()
    @State private var activeSheet: WebSheet?

    let title: String
    let path: String
    let autoLandscape: Bool

    init(title: String, path: String, autoLandscape: Bool = false) {
        self.title = title
        self.path = path
        self.autoLandscape = autoLandscape
    }

    private var isSelectCenter: Bool {
        path == WebSession.selectCenterPath
    }

    var body: some View {
        WebViewContainer(
            controller: controller,
            url: WebSession.url(path: path),
            fitLayout: autoLandscape
        )
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        if controller.canGoBack {
                            controller.goBack()
                        } else {
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("返回")
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if isSelectCenter, model.grabberEnabled {
                        Button {
                            activeSheet = .grabber
                        } label: {
                            Image(systemName: "bolt.fill")
                        }
                        .accessibilityLabel("抢课助手")
                    }

                    Button {
                        controller.goForward()
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(!controller.canGoForward)
                    .accessibilityLabel("前进")

                    if model.developerMode {
                        Button {
                            Task { @MainActor in
                                controller.sourceText = await controller.fetchSource()
                                activeSheet = .source(controller.sourceText)
                            }
                        } label: {
                            Image(systemName: "doc.text")
                        }
                        .accessibilityLabel("查看页面源码")
                    }

                    if controller.isLoading {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button {
                            controller.reload()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新")
                    }
                }
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .source(let text):
                    PageSourceSheet(text: text)
                case .grabber:
                    CourseGrabberView(controller: controller)
                        .environmentObject(model)
                }
            }
            .onAppear {
                if isSelectCenter {
                    model.activeGrabberController = controller
                }
                syncGrabber()
                if autoLandscape {
                    AppOrientation.lockLandscape()
                }
            }
            .onDisappear {
                if isSelectCenter, model.activeGrabberController === controller {
                    model.activeGrabberController = nil
                }
                if autoLandscape {
                    AppOrientation.restore()
                }
            }
            .onChange(of: model.grabberEnabled) { enabled in
                if !enabled, activeSheet?.id == "grabber" {
                    activeSheet = nil
                }
                syncGrabber()
            }
            .onChange(of: model.grabberConfig) { newValue in
                controller.setGrabberConfig(newValue)
            }
    }

    private func syncGrabber() {
        controller.configureGrabber(
            isSelectCenter: isSelectCenter,
            enabled: model.grabberEnabled,
            config: model.grabberConfig
        )
    }
}

enum WebSheet: Identifiable {
    case source(String)
    case grabber

    var id: String {
        switch self {
        case .source:
            return "source"
        case .grabber:
            return "grabber"
        }
    }
}

@MainActor
final class WebController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    var sourceText = ""
    weak var webView: WKWebView?
    var isSelectCenter = false
    var grabberEnabled = false
    var grabberConfig = GrabberConfig()
    private var didCreate = false

    func makeWebViewIfNeeded(url: URL, fitLayout: Bool = false) {
        guard !didCreate else { return }
        didCreate = true
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        if fitLayout {
            let userContent = WKUserContentController()
            userContent.addUserScript(
                WKUserScript(
                    source: WebLayout.fitScript,
                    injectionTime: .atDocumentEnd,
                    forMainFrameOnly: true
                )
            )
            config.userContentController = userContent
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.customUserAgent = desktopUserAgent
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.allowsLinkPreview = true
        webView = view
        view.load(URLRequest(url: url))
    }

    func reload() {
        webView?.reload()
    }

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func fetchSource() async -> String {
        guard let webView else { return "" }
        do {
            let result = try await webView.evaluateJavaScript(Scripts.pageSource)
            return result as? String ?? ""
        } catch {
            return ""
        }
    }

    private func updateState() {
        canGoBack = webView?.canGoBack ?? false
        canGoForward = webView?.canGoForward ?? false
        isLoading = webView?.isLoading ?? false
    }

    #if compiler(>=6.0)
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        updateState()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        updateState()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        updateState()
        installGrabberIfNeeded()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        updateState()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        updateState()
    }
    #else
    nonisolated func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        Task { @MainActor in self.updateState() }
    }

    nonisolated func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        Task { @MainActor in self.updateState() }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            self.updateState()
            self.installGrabberIfNeeded()
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.updateState() }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.updateState() }
    }
    #endif

    #if compiler(>=6.0)
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
    #else
    nonisolated func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        Task { @MainActor in
            if let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
        }
        return nil
    }
    #endif
}

@MainActor
struct WebViewContainer: UIViewRepresentable {
    @ObservedObject var controller: WebController
    let url: URL
    var fitLayout: Bool = false

    @MainActor
    func makeUIView(context: Context) -> WKWebView {
        controller.makeWebViewIfNeeded(url: url, fitLayout: fitLayout)
        return controller.webView ?? WKWebView()
    }

    @MainActor
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

@MainActor
struct PageSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let text: String
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text.isEmpty ? "暂无页面源码" : text)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .navigationTitle("页面源码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        UIPasteboard.general.string = text
                        copied = true
                    } label: {
                        Label(copied ? "已复制" : "复制", systemImage: "doc.on.doc")
                    }
                    .disabled(text.isEmpty)
                }
            }
        }
    }
}
