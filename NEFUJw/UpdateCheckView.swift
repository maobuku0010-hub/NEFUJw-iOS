import SwiftUI
import UIKit

@MainActor
struct UpdateCheckView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = UpdateCheckViewModel()

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    stateContent
                    footer
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("检查更新")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if model.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button {
                            Task { @MainActor in await model.check() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("重新检查更新")
                    }
                }
            }
            .task {
                await model.check()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Linda教务")
                        .font(.title2.bold())
                    Text("当前版本 \(model.currentVersionText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text("从 GitHub Releases 获取最新版本信息。检查更新仅访问 GitHub API，不上传任何个人或教务数据。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    @ViewBuilder
    private var stateContent: some View {
        switch model.state {
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                Text("正在检查更新…")
                    .font(.subheadline)
                Spacer(minLength: 0)
            }
            .cardBackground()

        case .upToDate(let info):
            VStack(alignment: .leading, spacing: 10) {
                Label("已是最新版本", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                Text("当前版本 \(info.currentVersion)（build \(info.currentBuild)）")
                    .font(.subheadline)
                Text("最新发布：\(info.releaseName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Link(destination: info.releaseURL) {
                    Label("查看 GitHub Releases", systemImage: "arrow.up.right.square")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()

        case .available(let info):
            VStack(alignment: .leading, spacing: 10) {
                Label("发现新版本 v\(info.latestVersion)", systemImage: "arrow.down.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.tint)
                Text("当前版本 \(info.currentVersion)（build \(info.currentBuild)）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if !info.releaseNotes.isEmpty {
                    Divider()
                    Text("更新内容")
                        .font(.subheadline.weight(.semibold))
                    Text(info.releaseNotes)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                Link(destination: info.releaseURL) {
                    Label("前往发布页下载", systemImage: "arrow.up.right.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                if let downloadURL = info.downloadURL {
                    Link(destination: downloadURL) {
                        Label("直接下载未签名 IPA", systemImage: "arrow.down.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    Text("未签名 IPA 需使用 iLoader、AltStore 等工具自签安装；下载前请核对发布说明。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()

        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label("检查更新失败", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("重试") {
                        Task { @MainActor in await model.check() }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Link("打开 GitHub Releases", destination: AppUpdateConfig.releasesURL)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("更新包通过 GitHub Releases 发布；本应用不提供自动安装。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("当前版本以应用信息中的 CFBundleShortVersionString 为准；版本号相同视为已是最新。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }
}
