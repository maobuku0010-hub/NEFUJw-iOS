import PDFKit
import SwiftUI
import UIKit

/// 原生 PDF 预览控件。支持自动缩放与双指缩放，不加载任何网页。
@MainActor
struct PortalPDFKitView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .systemGroupedBackground
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if context.coordinator.loadedURL != url {
            uiView.document = PDFDocument(url: url)
            uiView.autoScales = true
            context.coordinator.loadedURL = url
        }
    }

    final class Coordinator {
        var loadedURL: URL?
    }
}
