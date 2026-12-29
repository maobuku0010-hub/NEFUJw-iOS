import Foundation
import WebKit

/// 桌面浏览器 UA：移动端 UA 会被服务端拒绝返回 JSON，且桌面 DOM 结构与解析脚本匹配。
let desktopUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

/// 隐藏 WKWebView 取数：每次请求使用独立 WebView，共用默认 WebsiteDataStore 的登录 Cookie。
@MainActor
final class PageFetcher: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    private var loadContinuation: CheckedContinuation<Bool, Never>?
    private var timeoutTask: Task<Void, Never>?

    init(desktopUA: String = desktopUserAgent) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 768), configuration: config)
        view.customUserAgent = desktopUA
        self.webView = view
        super.init()
        view.navigationDelegate = self
    }

    /// 加载页面并等待加载完成，超时返回 false。
    func load(_ url: URL, timeout: TimeInterval = 30) async -> Bool {
        await withCheckedContinuation { continuation in
            self.loadContinuation = continuation
            timeoutTask?.cancel()
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(timeout, 1) * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.finishLoad(false)
            }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            webView.load(request)
        }
    }

    /// 执行脚本；字符串结果原样返回，对象结果转为 JSON 字符串，失败返回 nil。
    func evaluate(_ script: String) async -> String? {
        guard !script.isEmpty else { return nil }
        do {
            let result = try await webView.evaluateJavaScript(script)
            if let text = result as? String { return text }
            if result is NSNull { return nil }
            if let number = result as? NSNumber { return number.stringValue }
            if let dict = result as? [String: Any], JSONSerialization.isValidJSONObject(dict),
               let data = try? JSONSerialization.data(withJSONObject: dict),
               let text = String(data: data, encoding: .utf8) {
                return text
            }
            return nil
        } catch {
            return nil
        }
    }

    func close() {
        finishLoad(false)
        webView.stopLoading()
        webView.navigationDelegate = nil
    }

    private func finishLoad(_ ok: Bool) {
        timeoutTask?.cancel()
        timeoutTask = nil
        if let continuation = loadContinuation {
            loadContinuation = nil
            continuation.resume(returning: ok)
        }
    }

    // MARK: WKNavigationDelegate

    #if compiler(>=6.0)
    // Xcode 16 / iOS 18 SDK 起 WKNavigationDelegate 为 @MainActor。
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishLoad(true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishLoad(false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishLoad(false)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finishLoad(false)
    }
    #else
    // Xcode 15 的 WebKit 代理协议尚未标注 @MainActor。
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in self.finishLoad(true) }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.finishLoad(false) }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.finishLoad(false) }
    }

    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Task { @MainActor in self.finishLoad(false) }
    }
    #endif
}

// MARK: - 教务会话

enum WebEntryMode: String, CaseIterable, Identifiable, Hashable {
    case auto
    case direct
    case webvpn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自动"
        case .direct: return "直连"
        case .webvpn: return "WebVPN"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "优先直连，失败时切换到 WebVPN"
        case .direct: return "jwxt.nefu.edu.cn"
        case .webvpn: return "jwxt-443.webvpn.nefu.edu.cn（统一身份认证）"
        }
    }
}

@MainActor
final class WebSession {
    static let directBase = "https://jwxt.nefu.edu.cn"
    static let webVPNBase = "https://jwxt-443.webvpn.nefu.edu.cn"
    static let webVPNEntryURL = URL(string: "https://webvpn.nefu.edu.cn/go?https://jwxt.nefu.edu.cn/jsxsd/sso.jsp")!

    static let homePath = "/jsxsd/framework/xsMainV.htmlx"
    static let trainingPlanPath = "/jsxsd/pyfa/pyfa_query"
    static let timetablePath = "/jsxsd/xskb/xskb_list.do?viweType=0"
    static let selectCenterPath = "/jsxsd/xsxk/xklc_list"
    static let classroomPath = "/jsxsd/kbxx/jsjy_query"

    private static let directHomeURL = URL(string: directBase + homePath)!

    /// 当前生效线路。切到 WebVPN 后，所有教务页面与接口都使用 WebVPN 代理域名。
    static var base = directBase
    static var isWebVPN: Bool { base == webVPNBase }

    static func useDirect() { base = directBase }
    static func useWebVPN() { base = webVPNBase }

    static var homeURL: URL { URL(string: base + homePath) ?? directHomeURL }
    static var loginEntryURL: URL { isWebVPN ? webVPNEntryURL : homeURL }
    static var examURL: URL { url(path: "/jsxsd/xsks/xsksap_query") }
    static var gradeURL: URL { url(path: "/jsxsd/kscj/xsgccj_query") }
    static var courseScoreURL: URL { url(path: "/jsxsd/kscj/cjcx_frm") }
    static var trainingPlanURL: URL { url(path: "/jsxsd/pyfa/pyfa_query") }
    static var planPreviewURL: URL { url(path: "/jsxsd/pyfa/pyfapdf_query") }
    static var studentCardURL: URL { url(path: "/jsxsd/grxx/xsxx") }
    static var studentCardPDFURL: URL { url(path: "/jsxsd/grxx/xsxx_printpdf.do") }
    static var courseInfoURL: URL { url(path: "/jsxsd/xkgl/kkkcxxQuery") }
    static var graduationQueryURL: URL { url(path: "/jsxsd/xxwcqk/byqkcx.do") }
    static var academicProgressURL: URL { url(path: "/jsxsd/xxwcqk/xxwcqk_idxOntx.do") }
    static var academicProgressFrameURL: URL { url(path: "/jsxsd/xxwcqk/xxwcqkOnkclb.do?isdb=0&xs0101id=") }
    static var makeupQueryURL: URL { url(path: "/jsxsd/kscj/bkbm_query") }
    static var classroomURL: URL { url(path: "/jsxsd/kbxx/jsjy_query") }
    static var classroomQueryURL: URL { url(path: "/jsxsd/kbxx/jsjy_query2") }

    static func url(path: String) -> URL {
        URL(string: base + path) ?? directHomeURL
    }

    /// 把页面里解析出的链接归一到当前线路：直连绝对链接在 WebVPN 下改写到 WebVPN 域名。
    static func resolve(urlString raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            if isWebVPN, let host = url.host, host == "jwxt.nefu.edu.cn" {
                let path = url.path.isEmpty ? "/" : url.path
                let query = url.query.map { "?" + $0 } ?? ""
                return URL(string: base + path + query)
            }
            return url
        }
        return url(path: trimmed.hasPrefix("/") ? trimmed : "/" + trimmed)
    }

    /// 仅探测直连 HTTPS 是否可达；使用临时 URLSession，不携带登录凭据或 Cookie。
    static func probeDirect(timeout: TimeInterval = 6) async -> Bool {
        var request = URLRequest(url: directHomeURL)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(desktopUserAgent, forHTTPHeaderField: "User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 2
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let probe = URLSession(configuration: config)
        defer { probe.invalidateAndCancel() }
        do {
            let (_, response) = try await probe.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            return http.statusCode < 500
        } catch {
            return false
        }
    }

    static func timetableURL(term: String?, campus: String?) -> URL {
        var components = URLComponents(string: base + timetablePath) ?? URLComponents()
        var items = [URLQueryItem(name: "viweType", value: "0")]
        if let term, !term.isEmpty { items.append(URLQueryItem(name: "xnxq01id", value: term)) }
        if let campus, !campus.isEmpty { items.append(URLQueryItem(name: "kbjcmsid", value: campus)) }
        components.queryItems = items
        return components.url ?? homeURL
    }

    static func gradeDetailURL(id: String) -> URL {
        var components = URLComponents(string: base + "/jsxsd/kscj/xsgccj_view")!
        components.queryItems = [
            URLQueryItem(name: "type", value: "list"),
            URLQueryItem(name: "cj0703id", value: id)
        ]
        return components.url ?? homeURL
    }

    static func scoreDetailURL(ref: CourseScoreRef) -> URL {
        var components = URLComponents(string: base + "/jsxsd/kscj/pscj_list.do")!
        components.queryItems = [
            URLQueryItem(name: "xs0101id", value: ref.xs0101id),
            URLQueryItem(name: "jx0404id", value: ref.jx0404id),
            URLQueryItem(name: "cj0708id", value: ref.cj0708id),
            URLQueryItem(name: "zcj", value: ref.zcj)
        ]
        return components.url ?? homeURL
    }

    enum AutoLoginResult {
        case success(term: String)
        case failure(String)
    }

    /// 通用取数：加载页面 → 执行第一段脚本 → 等待就绪/延时 → 执行第二段脚本。
    func harvest(
        url: URL,
        script: String,
        postScript: String? = nil,
        readyScript: String? = nil,
        postDelay: TimeInterval = 2.6,
        timeout: TimeInterval = 30
    ) async -> String? {
        let fetcher = PageFetcher()
        defer { fetcher.close() }
        guard await fetcher.load(url, timeout: timeout) else { return nil }
        guard let postScript else {
            return await fetcher.evaluate(script)
        }
        _ = await fetcher.evaluate(script)
        if let readyScript {
            let deadline = Date().addingTimeInterval(max(0, postDelay))
            while Date() < deadline {
                if await fetcher.evaluate(readyScript) == "true" { break }
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        } else {
            let delay = max(0, postDelay)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        }
        return await fetcher.evaluate(postScript)
    }

    /// 登录态检测：nil 表示无法判定（网络或页面异常）。
    func checkLogin() async -> LoginCheck? {
        guard let json = await harvest(url: Self.homeURL, script: Scripts.loginCheck) else { return nil }
        return Parser.loginCheck(json)
    }

    /// 在当前登录状态下通过页面 fetch 下载文件（例如课表导出 xls）。
    func download(url: URL, base: URL? = nil) async -> Data? {
        let fetcher = PageFetcher()
        defer { fetcher.close() }
        guard await fetcher.load(base ?? Self.homeURL, timeout: 30) else { return nil }
        _ = await fetcher.evaluate(Scripts.downloadFile(url: url.absoluteString))
        for _ in 0..<200 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let text = await fetcher.evaluate("JSON.stringify(window.__dl||null)"),
                  let root = Parser.object(text) else { continue }
            if Parser.bool(root["done"]) {
                if Parser.bool(root["ok"]),
                   let base64 = root["b64"] as? String,
                   let data = Data(base64Encoded: base64) {
                    return data
                }
                return nil
            }
        }
        return nil
    }

    /// 在已登录页面内请求文本/JSON 接口（不打开接口地址，保留页面的 Cookie 与 Referer）。
    func fetchText(url: URL, base: URL? = nil) async -> WebTextResponse? {
        let fetcher = PageFetcher()
        defer { fetcher.close() }
        guard await fetcher.load(base ?? Self.homeURL, timeout: 30) else { return nil }
        _ = await fetcher.evaluate(Scripts.fetchText(url: url.absoluteString))
        for _ in 0..<150 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard let raw = await fetcher.evaluate("JSON.stringify(window.__ft||null)"),
                  let root = Parser.object(raw) else { continue }
            if Parser.bool(root["done"]) {
                return WebTextResponse(
                    text: Parser.string(root["text"]),
                    isLogin: Parser.bool(root["login"]),
                    status: Parser.int(root["status"]),
                    contentType: Parser.string(root["ct"]),
                    error: Parser.string(root["error"])
                )
            }
        }
        return nil
    }

    /// 在已登录页面内用 POST 表单请求接口（教室使用情况矩阵等）。
    func postFormText(
        url: URL,
        base: URL? = nil,
        form: [(String, String)]
    ) async -> WebTextResponse? {
        let fetcher = PageFetcher()
        defer { fetcher.close() }
        guard await fetcher.load(base ?? Self.homeURL, timeout: 30) else { return nil }
        _ = await fetcher.evaluate(Scripts.fetchFormText(url: url.absoluteString, form: form))
        for _ in 0..<150 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard let raw = await fetcher.evaluate("JSON.stringify(window.__ft||null)"),
                  let root = Parser.object(raw) else { continue }
            if Parser.bool(root["done"]) {
                return WebTextResponse(
                    text: Parser.string(root["text"]),
                    isLogin: Parser.bool(root["login"]),
                    status: Parser.int(root["status"]),
                    contentType: Parser.string(root["ct"]),
                    error: Parser.string(root["error"])
                )
            }
        }
        return nil
    }

    /// 用保存的账号自动填表登录；只有确认进入主页才判定成功。
    func autoLogin(account: String, password: String) async -> AutoLoginResult {
        let fetcher = PageFetcher()
        defer { fetcher.close() }
        guard await fetcher.load(Self.homeURL, timeout: 35) else {
            return .failure("无法打开教务登录页，请检查网络")
        }
        if let json = await fetcher.evaluate(Scripts.loginCheck),
           let check = Parser.loginCheck(json), check.ok {
            return .success(term: check.term)
        }
        var submitted = false
        var waited = 0.0
        while waited < 15 {
            if let json = await fetcher.evaluate(Scripts.alreadyLoggedIn),
               let root = Parser.object(json), Parser.bool(root["ok"]) {
                return .success(term: "")
            }
            if let json = await fetcher.evaluate(Scripts.loginFormReady),
               let root = Parser.object(json), Parser.bool(root["ready"]) {
                let result = await fetcher.evaluate(Scripts.loginSubmit(account: account, password: password))
                guard let object = Parser.object(result) else {
                    return .failure("登录提交失败")
                }
                if !Parser.bool(object["ok"]) {
                    let msg = Parser.string(object["msg"])
                    return .failure(msg.isEmpty ? "登录提交失败" : msg)
                }
                submitted = true
                break
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
            waited += 0.25
        }
        guard submitted else {
            return .failure("登录页加载超时，请稍后重试")
        }
        var waited2 = 0.0
        while waited2 < 25 {
            try? await Task.sleep(nanoseconds: 500_000_000)
            waited2 += 0.5
            if let json = await fetcher.evaluate(Scripts.loginCheck),
               let check = Parser.loginCheck(json), check.ok {
                return .success(term: check.term)
            }
            if let json = await fetcher.evaluate(Scripts.alreadyLoggedIn),
               let root = Parser.object(json), Parser.bool(root["ok"]) {
                return .success(term: "")
            }
        }
        return .failure("登录未完成，请检查账号密码或稍后重试")
    }
}

struct WebTextResponse {
    let text: String
    let isLogin: Bool
    let status: Int
    let contentType: String
    let error: String
}
