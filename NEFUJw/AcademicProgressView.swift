import Foundation
import SwiftUI

struct AcademicProgressSummaryRow: Identifiable {
    let id: String
    let category: String
    let metrics: [(label: String, value: String)]
    let isTotal: Bool
}

struct AcademicProgressElectiveCategory: Identifiable {
    let id: String
    let name: String
    let required: String
    let completed: String
}

struct AcademicProgressElective {
    let requiredTotal: String
    let completedTotal: String
    let categories: [AcademicProgressElectiveCategory]
}

struct AcademicProgressCourse: Identifiable {
    let id: String
    let name: String
    let term: String
    let code: String
    let credits: String
    let attribute: String
    let nature: String
    let status: String
    let score: String
    let extraFields: [(label: String, value: String)]
}

struct AcademicProgressSection: Identifiable {
    let id: String
    let prefix: String
    let name: String
    let requirement: String
    let completed: String
    let remaining: String
    let progress: Double
    let courses: [AcademicProgressCourse]
}

@MainActor
final class AcademicProgressViewModel: ObservableObject {
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?
    @Published var title = ""
    @Published var summary: [AcademicProgressSummaryRow] = []
    @Published var elective: AcademicProgressElective?
    @Published var sections: [AcademicProgressSection] = []

    func load(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        title = ""
        summary = []
        elective = nil
        sections = []
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        guard let json = await app.session.harvest(
            url: WebSession.academicProgressFrameURL,
            script: Scripts.academicProgress
        ), let root = Parser.object(json) else {
            error = "学业完成情况加载失败，请检查网络后重试"
            return
        }
        if Parser.bool(root["login"]) {
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return
        }

        title = Parser.string(root["title"])
        let summaryHeaders = academicStringArray(root["summaryHeaders"])
        let summaryRows = academicStringMatrix(root["summaryRows"])
        summary = makeSummary(headers: summaryHeaders, rows: summaryRows)
        elective = makeElective(
            headers: academicStringArray(root["electiveHeaders"]),
            rows: academicStringMatrix(root["electiveRows"])
        )
        let rawSections = root["sections"] as? [Any] ?? []
        sections = rawSections.enumerated().compactMap { entry -> AcademicProgressSection? in
            guard let object = entry.element as? [String: Any] else { return nil }
            return makeSection(object: object, index: entry.offset)
        }
    }

    private func makeSummary(headers: [String], rows: [[String]]) -> [AcademicProgressSummaryRow] {
        guard headers.count > 1 else { return [] }
        return rows.enumerated().map { entry in
            let index = entry.offset
            let row = entry.element
            let category = row.first ?? ""
            var metrics: [(label: String, value: String)] = []
            for column in 1..<headers.count {
                let label = headers[column]
                guard !label.isEmpty else { continue }
                let value = column < row.count ? row[column] : ""
                metrics.append((label, value.isEmpty ? "—" : value))
            }
            return AcademicProgressSummaryRow(
                id: "academic-summary-\(index)-\(category)",
                category: category,
                metrics: metrics,
                isTotal: category == "合计"
            )
        }
    }

    private func makeElective(headers: [String], rows: [[String]]) -> AcademicProgressElective? {
        guard headers.count >= 2, rows.count >= 2 else { return nil }
        let requiredRow = rows[0]
        let completedRow = rows[1]
        var categories: [AcademicProgressElectiveCategory] = []
        if headers.count > 2 {
            for column in 2..<headers.count {
                let name = headers[column]
                guard !name.isEmpty else { continue }
                categories.append(AcademicProgressElectiveCategory(
                    id: "academic-elective-\(column)-\(name)",
                    name: name,
                    required: column < requiredRow.count ? requiredRow[column] : "",
                    completed: column < completedRow.count ? completedRow[column] : ""
                ))
            }
        }
        return AcademicProgressElective(
            requiredTotal: requiredRow[safe: 1] ?? "",
            completedTotal: completedRow[safe: 1] ?? "",
            categories: categories
        )
    }

    private func makeSection(object: [String: Any], index: Int) -> AcademicProgressSection? {
        let prefix = Parser.string(object["prefix"]).trimmed
        let name = Parser.string(object["name"]).trimmed
        let requirement = Parser.string(object["requirement"]).trimmed
        guard !prefix.isEmpty || !name.isEmpty || !requirement.isEmpty else { return nil }

        let headers = academicStringArray(object["headers"])
        let rows = academicStringMatrix(object["rows"])
        return AcademicProgressSection(
            id: "academic-section-\(index)-\(prefix)-\(name)",
            prefix: prefix,
            name: name,
            requirement: requirement,
            completed: Parser.string(object["completed"]),
            remaining: Parser.string(object["remaining"]),
            progress: Parser.double(object["progress"]),
            courses: makeCourses(headers: headers, rows: rows, sectionIndex: index)
        )
    }

    private func makeCourses(headers: [String], rows: [[String]], sectionIndex: Int) -> [AcademicProgressCourse] {
        var headerIndex: [String: Int] = [:]
        for (index, header) in headers.enumerated() where !header.isEmpty {
            if headerIndex[header] == nil { headerIndex[header] = index }
        }
        let knownHeaders: Set<String> = [
            "修读学期", "课程编号", "课程名称", "学分", "课程属性",
            "课程性质", "修读情况", "总成绩", "课程成绩"
        ]

        return rows.enumerated().compactMap { entry -> AcademicProgressCourse? in
            let row = entry.element
            func cell(_ header: String) -> String {
                guard let index = headerIndex[header], index < row.count else { return "" }
                return row[index]
            }

            let name = cell("课程名称")
            let code = cell("课程编号")
            let term = cell("修读学期")
            guard !name.isEmpty || !code.isEmpty || !term.isEmpty else { return nil }

            var extraFields: [(label: String, value: String)] = []
            for (column, header) in headers.enumerated() where !header.isEmpty && !knownHeaders.contains(header) {
                guard column < row.count else { continue }
                let value = row[column]
                if !value.isEmpty { extraFields.append((header, value)) }
            }

            let score = cell("总成绩").isEmpty ? cell("课程成绩") : cell("总成绩")
            return AcademicProgressCourse(
                id: "academic-course-\(sectionIndex)-\(entry.offset)-\(code)",
                name: name,
                term: term,
                code: code,
                credits: cell("学分"),
                attribute: cell("课程属性"),
                nature: cell("课程性质"),
                status: cell("修读情况"),
                score: score,
                extraFields: extraFields
            )
        }
    }
}

private func academicStringArray(_ value: Any?) -> [String] {
    guard let raw = value as? [Any] else { return [] }
    return raw.map { Parser.string($0) }
}

private func academicStringMatrix(_ value: Any?) -> [[String]] {
    guard let raw = value as? [Any] else { return [] }
    return raw.map { item in
        guard let row = item as? [Any] else { return [] }
        return row.map { Parser.string($0) }
    }
}

@MainActor
struct AcademicProgressView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = AcademicProgressViewModel()

    private let metricColumns = [
        GridItem(.flexible(), spacing: 8, alignment: .leading),
        GridItem(.flexible(), spacing: 8, alignment: .leading),
        GridItem(.flexible(), spacing: 8, alignment: .leading)
    ]

    private var hasData: Bool {
        !model.title.isEmpty || !model.summary.isEmpty || model.elective != nil || !model.sections.isEmpty
    }

    var body: some View {
        Group {
            if model.loading || !model.hasLoaded {
                LoadingState("正在加载学业完成情况…")
            } else if let error = model.error {
                ErrorState(message: error) {
                    reload()
                }
            } else if !hasData {
                EmptyState(
                    "暂无学业完成情况",
                    systemImage: "chart.pie",
                    message: "当前账号暂无可展示的执行计划或学分完成数据"
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        headerCard

                        if !model.summary.isEmpty {
                            sectionTitle("学分总览")
                            ForEach(model.summary) { row in
                                summaryCard(row)
                            }
                        }

                        if let elective = model.elective {
                            sectionTitle("公选课学分要求")
                            electiveCard(elective)
                        }

                        if !model.sections.isEmpty {
                            sectionTitle("课程性质与选课组明细")
                            ForEach(model.sections) { section in
                                sectionCard(section)
                            }
                        }
                    }
                    .padding(12)
                }
                .refreshable {
                    await model.load(app: app)
                }
            }
        }
        .navigationTitle("学业完成情况")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.loading {
                    ProgressView()
                } else {
                    Button {
                        reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新学业完成情况")
                }
            }
        }
        .task {
            await model.load(app: app)
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.title.isEmpty ? "学业完成情况" : model.title)
                .font(.headline)
                .multilineTextAlignment(.leading)
            Text("执行计划学分总览与各课程性质修读明细")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 2)
            .padding(.top, 2)
    }

    private func summaryCard(_ row: AcademicProgressSummaryRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(row.category.isEmpty ? "课程性质" : row.category)
                    .font(.headline)
                if row.isTotal {
                    Text("合计")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

            LazyVGrid(columns: metricColumns, alignment: .leading, spacing: 8) {
                ForEach(row.metrics.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.metrics[index].label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(row.metrics[index].value)
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func electiveCard(_ elective: AcademicProgressElective) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("公选课")
                    .font(.headline)
                Spacer(minLength: 4)
                if !elective.requiredTotal.isEmpty || !elective.completedTotal.isEmpty {
                    Text("要求 \(elective.requiredTotal) · 已修 \(elective.completedTotal)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if elective.categories.isEmpty {
                Text("暂无公选课类别要求")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(elective.categories) { category in
                        HStack(spacing: 8) {
                            Text(category.name)
                                .font(.subheadline)
                            Spacer(minLength: 4)
                            Text("要求 \(category.required)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("·")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                            Text("已修 \(category.completed)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func sectionCard(_ section: AcademicProgressSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.name.isEmpty ? "课程明细" : section.name)
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                    if !section.requirement.isEmpty {
                        Text(section.requirement)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(section.prefix)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !section.completed.isEmpty || !section.remaining.isEmpty || section.progress > 0 {
                HStack(spacing: 10) {
                    if !section.completed.isEmpty {
                        Text("已修 \(section.completed)")
                    }
                    if !section.remaining.isEmpty {
                        Text("还需 \(section.remaining)")
                    }
                    Spacer(minLength: 4)
                    if section.progress > 0 {
                        Text("\(Int(section.progress.rounded()))%")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                ProgressView(value: min(max(section.progress, 0), 100), total: 100)
                    .tint(.accentColor)
            }

            if section.courses.isEmpty {
                Text("暂无修读课程")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            } else {
                VStack(spacing: 0) {
                    ForEach(section.courses.indices, id: \.self) { index in
                        courseRow(section.courses[index])
                        if index < section.courses.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func courseRow(_ course: AcademicProgressCourse) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(course.name.isEmpty ? "课程" : course.name)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if !course.status.isEmpty {
                    statusBadge(course.status)
                }
            }

            let meta = [course.term, course.code, course.credits.isEmpty ? "" : "\(course.credits) 学分"]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !meta.isEmpty {
                Text(meta)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            let classification = [course.attribute, course.nature]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !classification.isEmpty || !course.score.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if !classification.isEmpty {
                        Text(classification)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if !course.score.isEmpty {
                        Text("成绩 \(course.score)")
                            .font(.caption.weight(.medium))
                    }
                }
            }

            ForEach(course.extraFields.indices, id: \.self) { index in
                Text("\(course.extraFields[index].label)：\(course.extraFields[index].value)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
    }

    private func statusBadge(_ status: String) -> some View {
        let color: Color
        switch status {
        case "已修读":
            color = .green
        case "修读中":
            color = .blue
        case "待修读":
            color = .orange
        case "未通过", "不及格":
            color = .red
        default:
            color = .gray
        }
        return Text(status)
            .font(.caption2.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func reload() {
        Task { @MainActor in
            await model.load(app: app)
        }
    }
}
