import Foundation
import SwiftUI

@MainActor
final class StudentCardViewModel: ObservableObject {
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?
    @Published var pdfURL: URL?

    func load(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        guard let data = await app.session.download(url: WebSession.studentCardPDFURL),
              !data.isEmpty else {
            error = "学籍卡片加载失败，请检查网络或登录状态后重试"
            return
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NEFUJwPortalDocuments", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appendingPathComponent("student_card.pdf")
            try data.write(to: file, options: .atomic)
            pdfURL = file
        } catch {
            self.error = "学籍卡片 PDF 保存失败"
        }
    }
}

@MainActor
struct StudentCardView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = StudentCardViewModel()

    var body: some View {
        Group {
            if let url = model.pdfURL {
                PortalPDFKitView(url: url)
                    .ignoresSafeArea(edges: .bottom)
            } else if model.loading || !model.hasLoaded {
                LoadingState("正在加载学籍卡片…")
            } else if let error = model.error {
                ErrorState(message: error) {
                    reload()
                }
            } else {
                EmptyState(
                    "暂无学籍卡片",
                    systemImage: "person.text.rectangle",
                    message: "教务系统暂未返回可预览的学籍卡片"
                )
            }
        }
        .navigationTitle("学籍卡片")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if model.loading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button {
                        reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新学籍卡片")
                }

                if let url = model.pdfURL {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("导出或分享学籍卡片 PDF")
                }
            }
        }
        .task {
            await model.load(app: app)
        }
    }

    private func reload() {
        Task { @MainActor in
            await model.load(app: app)
        }
    }
}
