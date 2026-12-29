import SwiftUI

enum TimetableSheet: Identifiable {
    case detail(Course)
    case editor(Course?)
    case share(URL)

    var id: String {
        switch self {
        case .detail(let course):
            return "detail-\(course.id)"
        case .editor(let course):
            return "editor-\(course?.id ?? "new")"
        case .share(let url):
            return "share-\(url.lastPathComponent)"
        }
    }
}

@MainActor
struct TimetableView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sheet: TimetableSheet?
    @State private var displayMode: TimetableDisplayMode = .week
    @State private var monthCursor = Date()
    @State private var yearCursor = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar
                modeBar
                notices
                content
            }
            .navigationTitle("我的课表")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        sheet = .editor(nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("添加课程")

                    if model.timetableLoading {
                        ProgressView()
                    } else {
                        Button {
                            Task { @MainActor in await reload() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新课表")
                    }

                    Menu {
                        Button {
                            Task { @MainActor in
                                if let url = await model.exportTimetable() {
                                    sheet = .share(url)
                                }
                            }
                        } label: {
                            Label("导出课表文件", systemImage: "square.and.arrow.up")
                        }
                        .disabled(model.timetable?.exportUrl.isEmpty ?? true)

                        Button {
                            sheet = .editor(nil)
                        } label: {
                            Label("添加课程", systemImage: "plus")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(item: $sheet) { item in
                sheetContent(item)
            }
        }
    }

    // MARK: 筛选栏

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                OptionMenu(
                    title: "学期",
                    options: model.timetable?.terms ?? [],
                    selected: model.ttTerm,
                    disabled: model.timetableLoading
                ) { value in
                    Task { @MainActor in
                        await model.loadTimetable(
                            term: value,
                            campus: model.ttCampus.isEmpty ? nil : model.ttCampus
                        )
                    }
                }

                OptionMenu(
                    title: "校区",
                    options: model.timetable?.campuses ?? [],
                    selected: model.ttCampus,
                    disabled: model.timetableLoading
                ) { value in
                    Task { @MainActor in
                        await model.loadTimetable(
                            term: model.ttTerm.isEmpty ? nil : model.ttTerm,
                            campus: value
                        )
                    }
                }

                if displayMode == .week {
                    weekMenu

                    if model.homeTerm.isEmpty || model.ttTerm == model.homeTerm {
                        Button {
                            model.goToCurrentWeek()
                        } label: {
                            Text("本周")
                                .font(.subheadline)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    model.currentWeek == model.realWeek
                                        ? Color.accentColor.opacity(0.18)
                                        : Color.gray.opacity(0.14)
                                )
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if model.timetableLoading {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private var modeBar: some View {
        VStack(spacing: 4) {
            Picker(
                "课表视图",
                selection: Binding(
                    get: { displayMode },
                    set: { setDisplayMode($0) }
                )
            ) {
                ForEach(TimetableDisplayMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(modeHint)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var modeHint: String {
        switch displayMode {
        case .week: return "左右滑动课表可切换周次"
        case .month: return "点日期可打开该周课表；下方列出本月全部课节"
        case .year: return "点月份查看该月课节"
        case .progress: return "按当前时间统计已完成节次；考试不计入课程进度"
        }
    }

    private var weekMenu: some View {
        Menu {
            ForEach(Array(1...max(model.maxWeek, 1)), id: \.self) { week in
                Button {
                    model.selectWeek(week)
                } label: {
                    if week == model.currentWeek {
                        Label("第\(week)周", systemImage: "checkmark")
                    } else {
                        Text("第\(week)周")
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("第\(model.currentWeek)周")
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.gray.opacity(0.14))
            .clipShape(Capsule())
        }
    }

    // MARK: 提示

    @ViewBuilder
    private var notices: some View {
        if let error = model.timetableError {
            NoticeBanner(
                text: error,
                systemImage: model.sessionExpired
                    ? "person.crop.circle.badge.exclamationmark"
                    : "exclamationmark.triangle",
                tint: .orange,
                actionTitle: "重试",
                action: {
                    Task { @MainActor in await reload() }
                }
            )
        }
        if model.timetableFromCache, !model.timetableLoading {
            NoticeBanner(
                text: "当前显示本地缓存，下拉刷新获取最新课表",
                systemImage: "internaldrive",
                tint: .blue
            )
        }
    }

    // MARK: 主体

    @ViewBuilder
    private var content: some View {
        if model.timetable != nil || !model.effectiveCourses.isEmpty {
            if model.effectiveCourses.isEmpty {
                ScrollView {
                    EmptyState(
                        "暂无课程",
                        systemImage: "calendar.badge.exclamationmark",
                        message: "可在右上角添加本地课程，或下拉刷新教务课表"
                    )
                }
                .refreshable { await reload() }
            } else {
                switch displayMode {
                case .week:
                    TimetableGridView(onRefresh: { await reload() }) { course in
                        sheet = .detail(course)
                    }
                case .month:
                    TimetableMonthView(
                        month: $monthCursor,
                        onSelectDate: { date in openWeek(for: date) },
                        onCourseTap: { course in sheet = .detail(course) }
                    )
                case .year:
                    TimetableYearView(year: $yearCursor) { date in
                        openMonth(date)
                    }
                case .progress:
                    TimetableProgressView()
                }
            }
        } else if model.timetableLoading {
            LoadingState("正在加载课表…")
        } else if let error = model.timetableError {
            ScrollView {
                ErrorState(message: error) {
                    Task { @MainActor in await reload() }
                }
            }
            .refreshable { await reload() }
        } else {
            ScrollView {
                EmptyState(
                    "暂无课表",
                    systemImage: "calendar.badge.exclamationmark",
                    message: "请先在设置页登录教务账号，然后下拉刷新"
                )
            }
            .refreshable { await reload() }
        }
    }

    @ViewBuilder
    private func sheetContent(_ item: TimetableSheet) -> some View {
        switch item {
        case .detail(let course):
            CourseDetailView(
                course: course,
                onEdit: { sheet = .editor(course) },
                onDelete: {
                    model.deleteCourse(course)
                    sheet = nil
                },
                onClose: { sheet = nil }
            )
        case .editor(let course):
            CourseEditorView(initial: course) {
                sheet = nil
            }
        case .share(let url):
            ExportShareView(url: url)
        }
    }

    private func reload() async {
        await model.loadTimetable(
            term: model.ttTerm.isEmpty ? nil : model.ttTerm,
            campus: model.ttCampus.isEmpty ? nil : model.ttCampus
        )
    }

    private var referenceDate: Date {
        model.dates(forWeek: model.currentWeek).first ?? Date()
    }

    private func startOfMonth(_ date: Date) -> Date {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        return Calendar.current.date(from: components) ?? date
    }

    private func setDisplayMode(_ newMode: TimetableDisplayMode) {
        let oldMode = displayMode
        guard oldMode != newMode else { return }

        if newMode == .month {
            if oldMode == .week || oldMode == .progress {
                monthCursor = startOfMonth(referenceDate)
            } else if oldMode == .year {
                let year = Calendar.current.component(.year, from: yearCursor)
                let month = Calendar.current.component(.month, from: monthCursor)
                monthCursor = Calendar.current.date(
                    from: DateComponents(year: year, month: month, day: 1)
                ) ?? startOfMonth(yearCursor)
            }
        } else if newMode == .year {
            if oldMode == .month {
                yearCursor = monthCursor
            } else if oldMode == .week || oldMode == .progress {
                yearCursor = referenceDate
            }
        }

        displayMode = newMode
    }

    private func openWeek(for date: Date) {
        guard let week = model.timetableWeek(containing: date) else { return }
        model.selectWeek(week)
        displayMode = .week
    }

    private func openMonth(_ date: Date) {
        monthCursor = startOfMonth(date)
        displayMode = .month
    }
}

// MARK: - 周视图网格

@MainActor
struct TimetableGridView: View {
    @EnvironmentObject private var model: AppModel
    let onRefresh: () async -> Void
    let onCourseTap: (Course) -> Void

    init(onRefresh: @escaping () async -> Void, onCourseTap: @escaping (Course) -> Void) {
        self.onRefresh = onRefresh
        self.onCourseTap = onCourseTap
    }

    private let axisWidth: CGFloat = 44
    private let headerHeight: CGFloat = 56
    private let sectionHeight: CGFloat = 66
    private let dayNames = ["一", "二", "三", "四", "五", "六", "日"]
    private let sectionTimes: [(String, String)] = [
        ("08:00", "08:45"), ("08:50", "09:35"), ("10:05", "10:50"), ("10:55", "11:40"),
        ("13:40", "14:25"), ("14:30", "15:15"), ("15:35", "16:20"), ("16:25", "17:10"),
        ("18:00", "18:45"), ("18:50", "19:35"), ("19:40", "20:25"), ("20:30", "21:15")
    ]

    var body: some View {
        GeometryReader { geo in
            let dayWidth = max((geo.size.width - axisWidth) / 7, 1)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    headerRow(dayWidth: dayWidth)
                    HStack(alignment: .top, spacing: 0) {
                        axisColumn
                        ForEach(1...7, id: \.self) { day in
                            dayColumn(day: day, dayWidth: dayWidth)
                        }
                    }
                }
            }
            .refreshable { await onRefresh() }
            .simultaneousGesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { value in
                        let horizontal = value.translation.width
                        let vertical = value.translation.height
                        guard abs(horizontal) > 48, abs(horizontal) > abs(vertical) * 1.4 else { return }
                        let target = model.currentWeek + (horizontal < 0 ? 1 : -1)
                        let clamped = min(max(target, 1), max(model.maxWeek, 1))
                        guard clamped != model.currentWeek else { return }
                        withAnimation(.easeInOut(duration: 0.18)) {
                            model.selectWeek(clamped)
                        }
                    }
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func headerRow(dayWidth: CGFloat) -> some View {
        let dates = model.dates(forWeek: model.currentWeek)
        return HStack(spacing: 0) {
            Text(monthLabel(dates))
                .font(.caption.weight(.semibold))
                .frame(width: axisWidth, height: headerHeight)

            ForEach(0..<7, id: \.self) { index in
                let date = dates[safe: index] ?? Date()
                let isToday = Calendar.current.isDateInToday(date)
                VStack(spacing: 2) {
                    Text(dayNames[index])
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("\(Calendar.current.component(.day, from: date))")
                        .font(.subheadline)
                        .fontWeight(isToday ? .bold : .regular)
                        .foregroundStyle(isToday ? Color.accentColor : Color.primary)
                        .frame(width: 28, height: 28)
                        .background(isToday ? Color.accentColor.opacity(0.16) : Color.clear)
                        .clipShape(Circle())
                }
                .frame(width: dayWidth, height: headerHeight)
            }
        }
    }

    private func monthLabel(_ dates: [Date]) -> String {
        guard let first = dates.first, let last = dates.last else { return "" }
        let firstMonth = Calendar.current.component(.month, from: first)
        let lastMonth = Calendar.current.component(.month, from: last)
        return firstMonth == lastMonth ? "\(firstMonth)月" : "\(firstMonth)-\(lastMonth)月"
    }

    private var axisColumn: some View {
        VStack(spacing: 0) {
            ForEach(1...12, id: \.self) { section in
                let time = sectionTimes[safe: section - 1] ?? ("", "")
                VStack(spacing: 1) {
                    Text("\(section)")
                        .font(.caption.weight(.semibold))
                    Text(time.0)
                        .font(.system(size: 8))
                    Text(time.1)
                        .font(.system(size: 8))
                }
                .foregroundStyle(.secondary)
                .frame(width: axisWidth, height: sectionHeight)
            }
        }
    }

    private func dayColumn(day: Int, dayWidth: CGFloat) -> some View {
        let courses = model.effectiveCourses
            .filter { $0.day == day && model.inWeek($0, week: model.currentWeek) }
            .sorted { lhs, rhs in
                if lhs.displaySectionStart != rhs.displaySectionStart {
                    return lhs.displaySectionStart < rhs.displaySectionStart
                }
                return lhs.name < rhs.name
            }
        let groups = groupOverlapping(courses)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<12, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: sectionHeight)
                        .overlay(
                            Rectangle()
                                .stroke(Color.gray.opacity(0.18), lineWidth: 0.5)
                        )
                }
            }

            ForEach(groups.indices, id: \.self) { groupIndex in
                let group = groups[groupIndex]
                let columnWidth = max((dayWidth - 4) / CGFloat(max(group.count, 1)), 1)
                ForEach(group.indices, id: \.self) { index in
                    let course = group[index]
                    let start = min(max(course.displaySectionStart, 1), 12)
                    let end = min(max(course.displaySectionEnd, start), 12)
                    let span = end - start + 1
                    CourseBlockCard(course: course)
                        .frame(
                            width: max(columnWidth - 2, 1),
                            height: CGFloat(span) * sectionHeight - 4
                        )
                        .offset(
                            x: CGFloat(index) * columnWidth + 2,
                            y: CGFloat(start - 1) * sectionHeight + 2
                        )
                        .onTapGesture { onCourseTap(course) }
                }
            }
        }
        .frame(width: dayWidth, height: CGFloat(12) * sectionHeight, alignment: .topLeading)
    }

    private func groupOverlapping(_ courses: [Course]) -> [[Course]] {
        var groups: [[Course]] = []
        for course in courses {
            if let lastIndex = groups.indices.last,
               groups[lastIndex].contains(where: { $0.displaySectionEnd >= course.displaySectionStart }) {
                groups[lastIndex].append(course)
            } else {
                groups.append([course])
            }
        }
        return groups
    }
}

@MainActor
struct CourseBlockCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let course: Course

    private var baseColor: Color {
        if course.isExam { return Color.orange }
        if course.isLocal { return Color.blue }
        let palette: [Color] = [
            Color(hex: 0x7C6CF0), Color(hex: 0x3D8B37), Color(hex: 0xC9A227), Color(hex: 0xC25B6E),
            Color(hex: 0x2E7BA6), Color(hex: 0x8D7B66), Color(hex: 0x2E8B7B), Color(hex: 0xC07221)
        ]
        let seed = course.name.unicodeScalars.reduce(0) { (($0 &* 31) &+ Int($1.value)) & 0x7FFFFFFF }
        return palette[seed % palette.count]
    }

    var body: some View {
        let base = baseColor
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(base.opacity(colorScheme == .dark ? 0.32 : 0.18))

            VStack(alignment: .leading, spacing: 1) {
                Text(course.room.isEmpty ? course.name : "\(course.name) @\(course.room)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.92) : base)
                    .lineLimit(5)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(3)

            if course.isExam || course.isLocal {
                Circle()
                    .fill(course.isExam ? Color.orange : Color.blue)
                    .frame(width: 6, height: 6)
                    .padding(2)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
    }
}

// MARK: - 课程详情 / 编辑 / 导出

@MainActor
struct CourseDetailView: View {
    let course: Course
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void
    @State private var confirmDelete = false

    private var fields: [(String, String)] {
        var rows: [(String, String)] = []
        rows.append(("时间", course.weeksText))
        let start = course.sectionStart > 0 ? course.sectionStart : course.displaySectionStart
        let end = course.sectionEnd > 0 ? course.sectionEnd : course.displaySectionEnd
        rows.append(("节次", "第\(start)-\(end)节"))
        rows.append(("教师", course.teacher))
        rows.append(("地点", course.room))
        rows.append(("课程编号", course.code))
        rows.append(("其他", course.extra))
        return rows.filter { !$0.1.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(fields.indices, id: \.self) { index in
                        InfoRow(label: fields[index].0, value: fields[index].1)
                    }
                    if course.isLocal {
                        Text("这是本机新增的课程，不会修改教务系统数据。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(course.name)
                }

                if course.isExam {
                    Section {
                        Text("该课程由考试安排生成，可在设置中关闭“考试加入课表”来隐藏全部考试。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        Button("编辑课程") {
                            onEdit()
                        }
                        Button("删除课程", role: .destructive) {
                            confirmDelete = true
                        }
                    }
                }
            }
            .navigationTitle("课程详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { onClose() }
                }
            }
            .confirmationDialog("删除课程", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) { onDelete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("此操作只影响本机课表，可在设置中恢复教务原始课表。")
            }
        }
    }
}

@MainActor
struct CourseEditorView: View {
    @EnvironmentObject private var model: AppModel
    let initial: Course?
    let onFinish: () -> Void

    @State private var name: String
    @State private var day: Int
    @State private var weekStart: Int
    @State private var weekEnd: Int
    @State private var sectionStart: Int
    @State private var sectionEnd: Int
    @State private var teacher: String
    @State private var room: String
    @State private var weeksText: String
    @State private var error = ""

    private let dayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    init(initial: Course?, onFinish: @escaping () -> Void) {
        self.initial = initial
        self.onFinish = onFinish
        _name = State(initialValue: initial?.name ?? "")
        _day = State(initialValue: min(max(initial?.day ?? 1, 1), 7))
        let ws = initial?.weekStart ?? 1
        _weekStart = State(initialValue: ws > 0 ? min(ws, 30) : 1)
        let we = initial?.weekEnd ?? 18
        _weekEnd = State(initialValue: we > 0 ? min(we, 30) : 18)
        let ss = initial?.sectionStart ?? 1
        _sectionStart = State(initialValue: ss > 0 ? min(ss, 12) : 1)
        let se = initial?.sectionEnd ?? 2
        _sectionEnd = State(initialValue: se > 0 ? min(se, 12) : 2)
        _teacher = State(initialValue: initial?.teacher ?? "")
        _room = State(initialValue: initial?.room ?? "")
        _weeksText = State(initialValue: initial?.weeksText ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("课程名称", text: $name)
                    TextField("教师", text: $teacher)
                    TextField("地点", text: $room)
                    TextField("时间说明（可选，如 1-16周[1-2节]）", text: $weeksText)
                }

                Section("星期与节次") {
                    Stepper("星期：\(dayNames[max(min(day, 7), 1) - 1])", value: $day, in: 1...7)
                    Stepper("起始节：第\(sectionStart)节", value: $sectionStart, in: 1...12)
                    Stepper("结束节：第\(sectionEnd)节", value: $sectionEnd, in: 1...12)
                }

                Section("周次") {
                    Stepper("起始周：第\(weekStart)周", value: $weekStart, in: 1...30)
                    Stepper("结束周：第\(weekEnd)周", value: $weekEnd, in: 1...30)
                }

                if !error.isEmpty {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(initial == nil ? "添加课程" : "编辑课程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onFinish() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmed
        guard !trimmedName.isEmpty else {
            error = "请填写课程名称"
            return
        }
        guard sectionStart <= sectionEnd else {
            error = "起始节不能大于结束节"
            return
        }
        guard weekStart <= weekEnd else {
            error = "起始周不能大于结束周"
            return
        }
        let course = Course(
            id: initial?.id ?? "",
            name: trimmedName,
            slot: sectionStart,
            day: day,
            weeksText: weeksText.trimmed,
            weekStart: weekStart,
            weekEnd: weekEnd,
            sectionStart: sectionStart,
            sectionEnd: sectionEnd,
            teacher: teacher.trimmed,
            room: room.trimmed,
            code: initial?.code ?? "",
            extra: initial?.extra ?? ""
        )
        model.saveCourse(course, editingId: initial?.id)
        onFinish()
    }
}

@MainActor
struct ExportShareView: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "doc.text")
                    .font(.system(size: 42))
                    .foregroundStyle(.tint)
                Text("课表文件已生成")
                    .font(.headline)
                Text(url.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ShareLink(item: url) {
                    Label("分享 / 保存到“文件”", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                Spacer(minLength: 0)
            }
            .padding(24)
            .navigationTitle("导出课表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
