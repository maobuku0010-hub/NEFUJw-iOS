import Foundation
import PDFKit
import SwiftUI
import UIKit

/// 同一时间只展示一个本地 PDF 预览。
struct TrainingPlanPDFPreviewRequest: Identifiable {
    let id = UUID()
    let url: URL
}

enum TrainingPlanPDFError: LocalizedError {
    case emptyDocument

    var errorDescription: String? {
        "培养方案 PDF 生成失败"
    }
}

/// 将教务系统培养方案查询结果排版为 A4 横向 PDF。
/// 表格会按列宽自动折行，并在跨页时重复表头。
@MainActor
enum TrainingPlanPDFRenderer {
    private static let pageSize = CGSize(width: 841.89, height: 595.28)
    private static let margin: CGFloat = 28
    private static let footerHeight: CGFloat = 22
    private static let tableHeaderHeight: CGFloat = 24
    private static let defaultHeaders = [
        "开课学期", "课程编号", "课程名称", "开课单位", "学分",
        "总学时", "考核方式", "课程性质", "课程属性", "考试"
    ]

    static func writeFile(data: TrainingPlanData) throws -> URL {
        let pdf = render(data: data)
        guard !pdf.isEmpty else { throw TrainingPlanPDFError.emptyDocument }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NEFUJwExports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("培养方案.pdf")
        try pdf.write(to: url, options: .atomic)
        return url
    }

    // MARK: 页面

    private static func render(data: TrainingPlanData) -> Data {
        let headers = data.headers.isEmpty ? defaultHeaders : data.headers
        let rows = data.rows.map { row in
            headers.indices.map { row[safe: $0] ?? "" }
        }
        let widths = columnWidths(for: headers)
        let contentWidth = widths.reduce(0, +)
        let pageRect = CGRect(origin: .zero, size: pageSize)
        let bodyLimit = pageSize.height - margin - footerHeight

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "培养方案",
            kCGPDFContextCreator as String: "林大教务"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)

        return renderer.pdfData { context in
            var page = 0
            var rowIndex = 0

            while page == 0 || rowIndex < rows.count {
                context.beginPage()
                page += 1

                UIColor.white.setFill()
                UIRectFill(pageRect)

                var y = margin
                if page == 1 {
                    y = drawTitle(data: data, startY: y, contentWidth: contentWidth)
                } else {
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 11, weight: .semibold),
                        .foregroundColor: UIColor(white: 0.3, alpha: 1)
                    ]
                    NSAttributedString(string: "培养方案（续）", attributes: attrs)
                        .draw(at: CGPoint(x: margin, y: y))
                    y += 20
                }

                drawTableHeader(headers: headers, widths: widths, y: y)
                y += tableHeaderHeight

                if rows.isEmpty {
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 12),
                        .foregroundColor: UIColor(white: 0.45, alpha: 1)
                    ]
                    let text = NSAttributedString(string: "当前条件下暂无培养方案课程", attributes: attrs)
                    let size = text.size()
                    text.draw(at: CGPoint(
                        x: margin + (contentWidth - size.width) / 2,
                        y: y + 36
                    ))
                } else {
                    var drewOnPage = 0
                    while rowIndex < rows.count {
                        let row = rows[rowIndex]
                        let height = rowHeight(for: row, widths: widths)
                        if y + height > bodyLimit, drewOnPage > 0 { break }
                        if y + height > bodyLimit, drewOnPage == 0 {
                            // 极端长单元格：当前页至少放一行，避免死循环。
                            drawRow(
                                row, y: y, height: max(bodyLimit - y, 18),
                                widths: widths, index: rowIndex, isHeader: false
                            )
                            rowIndex += 1
                            break
                        }
                        drawRow(
                            row, y: y, height: height, widths: widths,
                            index: rowIndex, isHeader: false
                        )
                        rowIndex += 1
                        drewOnPage += 1
                        y += height
                    }
                }

                drawFooter(page: page)
                if rows.isEmpty { break }
            }
        }
    }

    private static func drawTitle(data: TrainingPlanData, startY: CGFloat, contentWidth: CGFloat) -> CGFloat {
        var y = startY
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 21, weight: .bold),
            .foregroundColor: UIColor(red: 0.11, green: 0.25, blue: 0.44, alpha: 1)
        ]
        NSAttributedString(string: "东北林业大学 · 培养方案", attributes: titleAttrs)
            .draw(at: CGPoint(x: margin, y: y))
        y += 30

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "zh_CN")
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm"
        let subtitle = "数据来源：教务系统培养方案查询（当前筛选） · 导出于 \(dateFormatter.string(from: Date()))"
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 9),
            .foregroundColor: UIColor(white: 0.45, alpha: 1)
        ]
        NSAttributedString(string: subtitle, attributes: subtitleAttrs)
            .draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 14))
        y += 16

        let required = requiredCourseCount(data: data, headers: data.headers.isEmpty ? defaultHeaders : data.headers)
        let summary = "共 \(data.rows.count) 门课程 · 总学分 \(formatNumber(data.totalCredits)) · 总学时 \(data.totalHours) · 必修 \(required) 门"
        let summaryAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: UIColor(white: 0.2, alpha: 1)
        ]
        NSAttributedString(string: summary, attributes: summaryAttrs)
            .draw(at: CGPoint(x: margin, y: y))
        y += 18

        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: y))
        line.addLine(to: CGPoint(x: pageSize.width - margin, y: y))
        UIColor(red: 0.16, green: 0.36, blue: 0.61, alpha: 0.25).setStroke()
        line.lineWidth = 0.8
        line.stroke()
        return y + 8
    }

    private static func drawTableHeader(headers: [String], widths: [CGFloat], y: CGFloat) {
        let rowRect = CGRect(
            x: margin, y: y, width: widths.reduce(0, +), height: tableHeaderHeight
        )
        UIColor(red: 0.16, green: 0.36, blue: 0.61, alpha: 1).setFill()
        UIRectFill(rowRect)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.5, weight: .semibold),
            .foregroundColor: UIColor.white
        ]
        var x = margin
        for (index, header) in headers.enumerated() {
            let width = widths[safe: index] ?? 0
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail
            var cellAttrs = attrs
            cellAttrs[.paragraphStyle] = paragraph
            NSAttributedString(string: header, attributes: cellAttrs)
                .draw(in: CGRect(x: x + 3, y: y + 4, width: max(width - 6, 1), height: tableHeaderHeight - 8))
            x += width
        }
        drawGrid(
            x: margin, y: y, width: rowRect.width, height: tableHeaderHeight,
            widths: widths, contentWidth: rowRect.width,
            color: UIColor(white: 1, alpha: 0.22)
        )
    }

    private static func drawRow(
        _ cells: [String],
        y: CGFloat,
        height: CGFloat,
        widths: [CGFloat],
        index: Int,
        isHeader: Bool
    ) {
        let rowWidth = widths.reduce(0, +)
        let rowRect = CGRect(x: margin, y: y, width: rowWidth, height: height)
        if !isHeader, index % 2 == 1 {
            UIColor(red: 0.97, green: 0.98, blue: 0.99, alpha: 1).setFill()
            UIRectFill(rowRect)
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.5),
            .foregroundColor: UIColor(white: 0.12, alpha: 1),
            .paragraphStyle: paragraph
        ]

        var x = margin
        for (column, cell) in cells.enumerated() {
            let width = widths[safe: column] ?? 0
            if !cell.isEmpty {
                NSAttributedString(string: cell, attributes: attrs)
                    .draw(in: CGRect(x: x + 4, y: y + 3, width: max(width - 8, 1), height: max(height - 6, 1)))
            }
            x += width
        }
        drawGrid(
            x: margin, y: y, width: rowWidth, height: height,
            widths: widths, contentWidth: rowWidth,
            color: UIColor(white: 0.8, alpha: 1)
        )
    }

    private static func drawGrid(
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        widths: [CGFloat],
        contentWidth: CGFloat,
        color: UIColor
    ) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(0.45)
        context.move(to: CGPoint(x: x, y: y))
        context.addLine(to: CGPoint(x: x + width, y: y))
        context.move(to: CGPoint(x: x, y: y + height))
        context.addLine(to: CGPoint(x: x + width, y: y + height))
        context.move(to: CGPoint(x: x, y: y))
        context.addLine(to: CGPoint(x: x, y: y + height))
        context.move(to: CGPoint(x: x + contentWidth, y: y))
        context.addLine(to: CGPoint(x: x + contentWidth, y: y + height))
        var lineX = x
        for lineWidth in widths {
            lineX += lineWidth
            context.move(to: CGPoint(x: lineX, y: y))
            context.addLine(to: CGPoint(x: lineX, y: y + height))
        }
        context.strokePath()
        context.restoreGState()
    }

    private static func drawFooter(page: Int) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8),
            .foregroundColor: UIColor(white: 0.5, alpha: 1)
        ]
        let text = NSAttributedString(string: "培养方案 · 第 \(page) 页", attributes: attrs)
        let size = text.size()
        text.draw(at: CGPoint(
            x: (pageSize.width - size.width) / 2,
            y: pageSize.height - margin - size.height
        ))
    }

    // MARK: 计算

    private static func columnWidths(for headers: [String]) -> [CGFloat] {
        let contentWidth = pageSize.width - margin * 2
        let weights = headers.map(columnWeight(for:))
        let total = weights.reduce(0, +)
        guard total > 0 else { return [] }
        return weights.map { contentWidth * $0 / total }
    }

    private static func columnWeight(for header: String) -> CGFloat {
        if header.contains("课程名称") { return 3.4 }
        if header.contains("开课单位") { return 2.2 }
        if header.contains("课程编号") { return 1.3 }
        if header.contains("开课学期") || header.contains("学期") { return 1.15 }
        if header.contains("课程性质") { return 1.25 }
        if header.contains("课程属性") { return 1.05 }
        if header.contains("考核") { return 1.1 }
        if header.contains("学分") { return 0.8 }
        if header.contains("学时") { return 0.85 }
        if header.contains("考试") { return 0.65 }
        return 1.1
    }

    private static func rowHeight(for row: [String], widths: [CGFloat]) -> CGFloat {
        var height: CGFloat = 18
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.5),
            .paragraphStyle: paragraph
        ]
        for (index, cell) in row.enumerated() {
            guard !cell.isEmpty, let width = widths[safe: index] else { continue }
            let bounds = NSAttributedString(string: cell, attributes: attrs).boundingRect(
                with: CGSize(width: max(width - 8, 1), height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            height = max(height, ceil(bounds.height) + 6)
        }
        return min(height, 76)
    }

    private static func requiredCourseCount(data: TrainingPlanData, headers: [String]) -> Int {
        guard let index = headers.firstIndex(where: { $0.contains("课程属性") }) else { return 0 }
        return data.rows.filter { row in
            (row[safe: index] ?? "").contains("必修")
        }.count
    }

    private static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.1f", value)
    }
}

// MARK: - 预览

@MainActor
private struct PDFKitView: UIViewRepresentable {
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

@MainActor
struct TrainingPlanPDFPreviewScreen: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL
    var allowsSharing: Bool = true

    init(url: URL, allowsSharing: Bool = true) {
        self.url = url
        self.allowsSharing = allowsSharing
    }

    var body: some View {
        NavigationStack {
            PDFKitView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("培养方案预览")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                    if allowsSharing {
                        ToolbarItem(placement: .primaryAction) {
                            ShareLink(item: url) {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .accessibilityLabel("下载或分享 PDF")
                        }
                    }
                }
        }
    }
}
