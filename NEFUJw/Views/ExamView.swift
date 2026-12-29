import SwiftUI

@MainActor
struct ExamView: View {
    @EnvironmentObject private var model: AppModel
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar
                notices
                content
            }
            .navigationTitle("考试安排")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if model.examLoading {
                        ProgressView()
                    } else {
                        Button {
                            Task { @MainActor in await reload() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新考试安排")
                    }
                }
            }
            .task {
                if model.examTerm.isEmpty {
                    let term = model.homeTerm.isEmpty ? model.ttTerm : model.homeTerm
                    if !term.isEmpty { model.examTerm = term }
                }
                await model.autoRefreshExamIfNeeded()
            }
            .alert("日历", isPresented: $showAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                OptionMenu(
                    title: "学期",
                    options: model.exam?.terms ?? [],
                    selected: model.examTerm,
                    disabled: model.examLoading
                ) { value in
                    Task { @MainActor in
                        await model.loadExams(
                            term: value,
                            category: model.examCategory.isEmpty ? nil : model.examCategory
                        )
                    }
                }

                OptionMenu(
                    title: "考试类别",
                    options: (model.exam?.categories ?? []).withAll("全部"),
                    selected: model.examCategory,
                    disabled: model.examLoading
                ) { value in
                    Task { @MainActor in
                        await model.loadExams(
                            term: model.examTerm.isEmpty ? nil : model.examTerm,
                            category: value
                        )
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var notices: some View {
        if model.examLoginExpired {
            NoticeBanner(
                text: "登录会话已失效，刷新时会尝试自动重新登录",
                systemImage: "person.crop.circle.badge.exclamationmark",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await reload() }
                }
            )
        }
        if let error = model.examError {
            NoticeBanner(
                text: error,
                systemImage: "exclamationmark.triangle",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await reload() }
                }
            )
        }
        if model.examFromCache, !model.examLoading {
            NoticeBanner(
                text: "当前显示本地缓存，下拉刷新获取最新考试安排",
                systemImage: "internaldrive",
                tint: .blue
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if let exam = model.exam {
            if exam.rows.isEmpty {
                ScrollView {
                    EmptyState(
                        "暂无考试安排",
                        systemImage: "pencil.and.list.clipboard",
                        message: exam.diag.isEmpty ? "当前条件下暂无考试安排" : exam.diag
                    )
                }
                .refreshable { await reload() }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(exam.rows.indices, id: \.self) { index in
                            ExamCardView(
                                headers: exam.headers,
                                row: exam.rows[index],
                                onAddCalendar: {
                                    Task { @MainActor in
                                        await addToCalendar(headers: exam.headers, row: exam.rows[index])
                                    }
                                }
                            )
                        }
                    }
                    .padding(12)
                }
                .refreshable { await reload() }
            }
        } else if model.examLoading {
            LoadingState("正在加载考试安排…")
        } else if let error = model.examError {
            ScrollView {
                ErrorState(message: error) {
                    Task { @MainActor in await reload() }
                }
            }
            .refreshable { await reload() }
        } else {
            ScrollView {
                EmptyState(
                    "暂无考试安排",
                    systemImage: "pencil.and.list.clipboard",
                    message: "登录后下拉刷新，或先在设置页保存账号"
                )
            }
            .refreshable { await reload() }
        }
    }

    private func reload() async {
        await model.loadExams(
            term: model.examTerm.isEmpty ? nil : model.examTerm,
            category: model.examCategory.isEmpty ? nil : model.examCategory
        )
    }

    private func addToCalendar(headers: [String], row: [String]) async {
        func cell(_ name: String) -> String {
            guard let index = headers.firstIndex(where: { $0.contains(name) }) else { return "" }
            return row[safe: index] ?? ""
        }
        let course = cell("课程名称")
        guard !course.isEmpty else {
            alertMessage = "无法识别课程名称"
            showAlert = true
            return
        }
        let timeText = cell("考试时间")
        guard let range = CalendarHelper.parseExamTime(timeText) else {
            alertMessage = "无法识别考试时间：\(timeText)"
            showAlert = true
            return
        }
        var lines: [String] = ["课程：\(course)"]
        if !cell("课程编号").isEmpty { lines.append("课程编号：\(cell("课程编号"))") }
        if !cell("授课教师").isEmpty { lines.append("授课教师：\(cell("授课教师"))") }
        if !cell("考试节次").isEmpty { lines.append("考试节次：\(cell("考试节次"))") }
        if !cell("考试时间").isEmpty { lines.append("考试时间：\(cell("考试时间"))") }
        if !cell("考场").isEmpty { lines.append("考场：\(cell("考场"))") }
        if !cell("座位号").isEmpty { lines.append("座位号：\(cell("座位号"))") }
        let location = [cell("考试校区"), cell("考场")]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let result = await CalendarHelper.addExamEvent(
            title: "\(course)考试",
            location: location,
            notes: lines.joined(separator: "\n"),
            start: range.start,
            end: range.end
        )
        alertMessage = result.message
        showAlert = true
    }
}

@MainActor
struct ExamCardView: View {
    let headers: [String]
    let row: [String]
    let onAddCalendar: () -> Void

    private var name: String {
        value("课程名称")
    }

    private var fields: [(String, String)] {
        var result: [(String, String)] = []
        for (index, header) in headers.enumerated() {
            if header == "序号" || header == "操作" || header.contains("课程名称") { continue }
            let cell = row[safe: index] ?? ""
            if !cell.isEmpty {
                result.append((header, cell))
            }
        }
        return result
    }

    private func value(_ headerName: String) -> String {
        guard let index = headers.firstIndex(where: { $0.contains(headerName) }) else { return "" }
        return row[safe: index] ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name.isEmpty ? "考试" : name)
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(fields.indices, id: \.self) { index in
                    InfoRow(label: fields[index].0, value: fields[index].1)
                }
            }
            if !value("考试时间").isEmpty {
                Button(action: onAddCalendar) {
                    Label("写入系统日历", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}
