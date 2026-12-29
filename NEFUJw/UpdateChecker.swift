import Foundation
import Combine

enum AppUpdateConfig {
    static let owner = "maobuku0010-hub"
    static let repository = "NEFUJw-iOS"
    static let apiURL = URL(string: "https://api.github.com/repos/\(owner)/\(repository)/releases/latest")!
    static let releasesURL = URL(string: "https://github.com/\(owner)/\(repository)/releases")!
    static let projectURL = URL(string: "https://github.com/\(owner)/\(repository)")!
    static let licenseURL = URL(string: "https://github.com/\(owner)/\(repository)/blob/main/LICENSE")!
    static let androidURL = URL(string: "https://github.com/kkkank/NEFUJwApp")!
    static let androidWebsiteURL = URL(string: "https://kkkank.github.io/NEFUJwApp/")!

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static var currentBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    }
}

enum AppVersion {
    static func normalized(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") {
            value.removeFirst()
        }
        return value
    }

    static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = components(lhs)
        let right = components(rhs)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a < b { return .orderedAscending }
            if a > b { return .orderedDescending }
        }
        return .orderedSame
    }

    private static func components(_ raw: String) -> [Int] {
        normalized(raw)
            .split(separator: ".")
            .map { part in
                let digits = part.prefix(while: { $0.isNumber })
                return Int(digits) ?? 0
            }
    }
}

struct AppUpdateInfo: Identifiable {
    let id = UUID()
    let currentVersion: String
    let currentBuild: String
    let latestVersion: String
    let releaseName: String
    let releaseNotes: String
    let releaseURL: URL
    let downloadURL: URL?
    let publishedAt: String?

    var isNewer: Bool {
        AppVersion.compare(latestVersion, currentVersion) == .orderedDescending
    }
}

struct UpdateCheckFailure: Error {
    let message: String
}

private struct GitHubRelease: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let publishedAt: String?
    let assets: [GitHubAsset]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }
}

private struct GitHubAsset: Decodable {
    let name: String
    let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
    }
}

enum UpdateChecker {
    static func latestRelease() async -> Result<AppUpdateInfo, UpdateCheckFailure> {
        var request = URLRequest(url: AppUpdateConfig.apiURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue(
            "LindaJiaowu-iOS/\(AppUpdateConfig.currentVersion)",
            forHTTPHeaderField: "User-Agent"
        )

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(UpdateCheckFailure(message: "检查更新失败：服务器响应异常。"))
            }
            switch http.statusCode {
            case 200:
                guard let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
                    return .failure(UpdateCheckFailure(message: "检查更新失败：版本信息格式异常。"))
                }
                let latestVersion = AppVersion.normalized(release.tagName)
                guard !latestVersion.isEmpty else {
                    return .failure(UpdateCheckFailure(message: "检查更新失败：未能解析最新版本号。"))
                }
                let releaseURL = URL(string: release.htmlURL) ?? AppUpdateConfig.releasesURL
                let ipaURL = release.assets?
                    .first(where: { $0.name.lowercased().hasSuffix(".ipa") })
                    .flatMap { URL(string: $0.browserDownloadURL) }
                let notes = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let info = AppUpdateInfo(
                    currentVersion: AppUpdateConfig.currentVersion,
                    currentBuild: AppUpdateConfig.currentBuild,
                    latestVersion: latestVersion,
                    releaseName: (release.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                        ? release.name!
                        : "v\(latestVersion)",
                    releaseNotes: notes,
                    releaseURL: releaseURL,
                    downloadURL: ipaURL,
                    publishedAt: release.publishedAt
                )
                return .success(info)
            case 404:
                return .failure(
                    UpdateCheckFailure(message: "暂未找到已发布的版本。仓库可能尚未发布 Release，请稍后再试。")
                )
            case 403:
                return .failure(
                    UpdateCheckFailure(message: "GitHub API 请求受限，请稍后再试，或直接前往 GitHub Releases 查看。")
                )
            default:
                return .failure(
                    UpdateCheckFailure(message: "检查更新失败（HTTP \(http.statusCode)），请稍后再试。")
                )
            }
        } catch {
            return .failure(UpdateCheckFailure(message: "检查更新失败，请检查网络后重试。"))
        }
    }
}

@MainActor
final class UpdateCheckViewModel: ObservableObject {
    enum State {
        case checking
        case upToDate(AppUpdateInfo)
        case available(AppUpdateInfo)
        case failed(String)
    }

    @Published var state: State = .checking
    @Published var isChecking = false

    var currentVersionText: String {
        let build = AppUpdateConfig.currentBuild
        if build.isEmpty {
            return AppUpdateConfig.currentVersion
        }
        return "\(AppUpdateConfig.currentVersion)（build \(build)）"
    }

    func check() async {
        guard !isChecking else { return }
        isChecking = true
        state = .checking
        let result = await UpdateChecker.latestRelease()
        switch result {
        case .success(let info):
            state = info.isNewer ? .available(info) : .upToDate(info)
        case .failure(let failure):
            state = .failed(failure.message)
        }
        isChecking = false
    }
}
