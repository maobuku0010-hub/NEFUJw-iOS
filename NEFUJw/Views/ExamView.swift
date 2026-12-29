import SwiftUI

@MainActor
struct ExamView: View {
    @EnvironmentObject private var model: AppModel
    @State private var alertMessage = ""
    @State private var showAlert = false
    @State private var showPastExams = false
    @State private var now = Date()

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
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                    if Task.isCancelled { break }
                    now = Date()
                }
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

                if completedCount > 0 || showPastExams {
                    Button {
                        showPastExams.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: showPastExams ? "eye.slash" : "eye")
                            Text(showPastExams ? "隐藏已考完" : "显示已考完（\(completedCount)）")
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            showPastExams
                                ? Color.accentColor.opacity(0.18)
                                : Color.gray.opacity(0.14)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showPastExams ? "隐藏已考完的考试" : "显示已考完的考试")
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
                let items = visibleItems
                if items.isEmpty {
                    ScrollView {
                        VStack(spacing: 12) {
                            EmptyState(
                                "暂无未考考试",
                                systemImage: "checkmark.seal",
                                message: "当前条件下的考试均已结束，可点击上方“显示已考完”查看历史考试。"
                            )
                            if !showPastExams, completedCount > 0 {
                                Button("显示已考完（\(completedCount)）") {
                                    showPastExams = true
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(.vertical, 24)
                    }
                    .refreshable { await reload() }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if let next = nextExam {
                                NextExamCard(item: next, now: now) {
                                    Task { @MainActor in
                                        await addToCalendar(headers: next.headers, row: next.row)
                                    }
                                }
                            }

                            ForEach(items) { item in
                                ExamCardView(
                                    headers: item.headers,
                                    row: item.row,
                                    isNext: item.id == nextExam?.id,
                                    isPast: item.isCompleted(asOf: now),
                                    onAddCalendar: {
                                        Task { @MainActor in
                                            await addToCalendar(headers: item.headers, row: item.row)
                                        }
                                    }
                                )
                            }

                            if !showPastExams, completedCount > 0 {
                                Text("已隐藏 \(completedCount) 场已考完的考试")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(12)
                    }
                    .refreshable { await reload() }
                }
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

    private var scheduleItems: [ExamScheduleItem] {
        guard let exam = model.exam else { return [] }
        return ExamScheduleBuilder.makeItems(headers: exam.headers, rows: exam.rows)
    }

    private var completedCount: Int {
        scheduleItems.filter { $0.isCompleted(asOf: now) }.count
    }

    private var nextExam: ExamScheduleItem? {
        ExamScheduleBuilder.nextExam(from: scheduleItems, asOf: now)
    }

    private var visibleItems: [ExamScheduleItem] {
        ExamScheduleBuilder.displayItems(from: scheduleItems, showPast: showPastExams, asOf: now)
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
    var isNext: Bool = false
    var isPast: Bool = false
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
            HStack(alignment: .center, spacing: 6) {
                Text(name.isEmpty ? "考试" : name)
                    .font(.headline)
                if isNext {
                    Text("下一场")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                }
                if isPast {
                    Text("已考完")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.gray.opacity(0.12))
                        .clipShape(Capsule())
                }
                Spacer(minLength: 0)
            }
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
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isNext ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
        )
    }
}

@MainActor
struct NextExamCard: View {
    let item: ExamScheduleItem
    let now: Date
    let onAddCalendar: () -> Void

    private var ongoing: Bool {
        item.isOngoing(asOf: now)
    }

    private var tint: Color {
        ongoing ? .orange : .accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(ongoing ? "正在进行的考试" : "下一场考试", systemImage: "bell.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Spacer(minLength: 6)
                Text(ExamScheduleBuilder.countdownText(for: item, asOf: now))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
            }

            Text(item.name.isEmpty ? "考试" : item.name)
                .font(.title3.bold())
                .multilineTextAlignment(.leading)

            if !item.displayTime.isEmpty {
                Label(item.displayTime, systemImage: "calendar")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            if !item.location.isEmpty {
                Label(item.location, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !item.seat.isEmpty {
                Label("座位号 \(item.seat)", systemImage: "number")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }

            Button(action: onAddCalendar) {
                Label("写入系统日历", systemImage: "calendar.badge.plus")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [tint.opacity(0.20), tint.opacity(0.07)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(tint.opacity(0.38), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
