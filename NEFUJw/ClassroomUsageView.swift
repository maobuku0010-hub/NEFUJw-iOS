import SwiftUI
import UIKit

private let classroomWeekdayShortLabels = ["一", "二", "三", "四", "五", "六", "日"]
private let classroomSectionOptions: [(value: String, label: String)] = [
    ("0102", "1-2"), ("0304", "3-4"), ("0506", "5-6"),
    ("0708", "7-8"), ("0910", "9-10"), ("1112", "11-12")
]

private let classroomDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

private func classroomDateString(_ date: Date) -> String {
    classroomDateFormatter.string(from: date)
}

private func classroomTokens(_ raw: String) -> [String] {
    raw.split(separator: ",")
        .map { String($0).trimmed }
        .filter { !$0.isEmpty }
}

private func classroomKindColor(_ kind: String) -> Color {
    switch kind {
    case "class": return .blue
    case "exam": return .red
    case "borrow": return .green
    case "grad": return .purple
    case "lock": return .gray
    default: return .orange
    }
}

@MainActor
struct ClassroomUsageView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = ClassroomUsageViewModel()
    @State private var showFilters = false
    @State private var roomSearch = ""
    @State private var onlyAllFree = false
    @State private var roomPage = 1
    private let roomPageSize = 20

    private var baseRooms: [ClassroomRoom] {
        model.matrix?.rooms ?? []
    }

    private var allFreeCount: Int {
        baseRooms.filter { room in room.cells.allSatisfy { $0.isEmpty } }.count
    }

    private var filteredRooms: [ClassroomRoom] {
        var result = baseRooms
        if onlyAllFree {
            result = result.filter { room in room.cells.allSatisfy { $0.isEmpty } }
        }
        let query = roomSearch.trimmed
        if !query.isEmpty {
            result = result.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.roomCode.localizedCaseInsensitiveContains(query)
                    || $0.roomType.localizedCaseInsensitiveContains(query)
            }
        }
        return result
    }

    private var totalPages: Int {
        max(1, Int(ceil(Double(filteredRooms.count) / Double(roomPageSize))))
    }

    private var currentPage: Int {
        min(max(roomPage, 1), totalPages)
    }

    private var pageRooms: [ClassroomRoom] {
        let start = (currentPage - 1) * roomPageSize
        return Array(filteredRooms.dropFirst(start).prefix(roomPageSize))
    }

    private var filterSummary: String {
        guard let options = model.formOptions else { return "" }
        let filters = model.filters
        var parts: [String] = []

        if let term = options.terms.first(where: { $0.value == filters.xnxqh })?.label {
            if !term.isEmpty { parts.append(term) }
        } else if !filters.xnxqh.isEmpty {
            parts.append(filters.xnxqh)
        }

        if filters.jyms == "1" {
            parts.append("按时间借用")
            if !filters.startDate.isEmpty || !filters.endDate.isEmpty {
                parts.append("\(filters.startDate) 至 \(filters.endDate)")
            }
        } else {
            parts.append("按周次借用")
            let weeks = classroomTokens(filters.selectZc)
            if weeks.count == 1 {
                parts.append("第\(weeks[0])周")
            } else if !weeks.isEmpty {
                parts.append("\(weeks.count)个周次")
            }
        }

        if !filters.xqbh.isEmpty,
           let label = options.campuses.first(where: { $0.value == filters.xqbh })?.label {
            parts.append(label)
        }
        if !filters.jxlbh.isEmpty,
           let label = model.buildingOptions.first(where: { $0.value == filters.jxlbh })?.label {
            parts.append(label)
        }
        if !filters.jsbh.isEmpty,
           let label = model.roomOptions.first(where: { $0.value == filters.jsbh })?.label {
            parts.append(label)
        }
        if !filters.jslx.isEmpty,
           let label = options.roomTypes.first(where: { $0.value == filters.jslx })?.label {
            parts.append(label)
        }
        if !filters.yx.isEmpty,
           let label = options.units.first(where: { $0.value == filters.yx })?.label {
            parts.append(label)
        }
        if !filters.rnrs.isEmpty {
            parts.append("座位\(filters.bjfh)\(filters.rnrs)")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Group {
            if model.formOptions == nil {
                if model.loading {
                    LoadingState("正在加载教室查询条件…")
                } else if let error = model.error {
                    ErrorState(message: error) {
                        reload()
                    }
                } else {
                    EmptyState(
                        "暂未获取到教室查询条件",
                        systemImage: "mappin.and.ellipse",
                        message: "请检查网络或登录状态后重试"
                    )
                }
            } else {
                mainContent
            }
        }
        .navigationTitle("教室使用情况")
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
                    .accessibilityLabel("刷新教室使用情况")
                }
            }
        }
        .task {
            await model.start(app: app)
        }
        .onChange(of: model.queryID) { _ in
            roomPage = 1
        }
        .onChange(of: onlyAllFree) { _ in
            roomPage = 1
        }
        .onChange(of: roomSearch) { _ in
            roomPage = 1
        }
        .onChange(of: totalPages) { newValue in
            if roomPage > newValue { roomPage = newValue }
        }
        .sheet(isPresented: $showFilters) {
            if let options = model.formOptions {
                ClassroomFilterSheet(
                    model: model,
                    options: options,
                    initial: model.filters
                ) { newFilters in
                    model.filters = newFilters
                    roomPage = 1
                    Task { @MainActor in
                        await model.query(app: app)
                    }
                }
            }
        }
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            header
            if let matrix = model.matrix {
                contentScroll(matrix)
            } else if model.loading {
                LoadingState("正在查询教室使用情况…")
            } else if let error = model.error {
                ErrorState(message: error) {
                    reload()
                }
            } else {
                EmptyState(
                    "设置筛选条件后点击查询",
                    systemImage: "mappin.and.ellipse",
                    message: "按周次或日期查询教室空闲与占用"
                )
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(filterSummary.isEmpty ? "当前筛选" : filterSummary)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                if model.loading {
                    Text("正在查询…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Button {
                showFilters = true
            } label: {
                Label("筛选", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(model.loading || model.formOptions == nil)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.gray.opacity(0.07))
    }

    private func contentScroll(_ matrix: ClassroomMatrix) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if model.loginExpired {
                    NoticeBanner(
                        text: "登录会话已失效，请重新登录后刷新教室使用情况",
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        tint: .orange,
                        actionTitle: "重试",
                        action: { reload() }
                    )
                } else if let error = model.error {
                    NoticeBanner(
                        text: error,
                        systemImage: "exclamationmark.triangle",
                        tint: .orange,
                        actionTitle: "重试",
                        action: { reload() }
                    )
                }

                if baseRooms.isEmpty {
                    EmptyState(
                        "暂无教室占用数据",
                        systemImage: "mappin.and.ellipse",
                        message: matrix.notice ?? "当前筛选条件下暂无教室数据，可调整周次或筛选条件后重新查询"
                    )
                } else {
                    summaryRow
                    searchRow
                    legend
                    if filteredRooms.isEmpty {
                        EmptyState(
                            "当前筛选下没有教室",
                            systemImage: "magnifyingglass",
                            message: "可以清空搜索或关闭“仅看全时段空闲”后重试"
                        )
                    } else {
                        matrixTable(columns: matrix.columns, rooms: pageRooms)
                        if totalPages > 1 {
                            pager
                        }
                    }
                }
            }
            .padding(12)
        }
        .refreshable {
            await model.query(app: app)
        }
    }

    private var summaryRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("共 \(baseRooms.count) 间 · 全部时段空闲 \(allFreeCount) 间")
                .font(.caption)
                .foregroundStyle(.secondary)
            if filteredRooms.count != baseRooms.count {
                Text("· 当前显示 \(filteredRooms.count) 间")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var searchRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜索教室名称或编号", text: $roomSearch)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !roomSearch.isEmpty {
                    Button {
                        roomSearch = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空教室搜索")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.gray.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Button {
                onlyAllFree.toggle()
            } label: {
                Label("仅看全时段空闲", systemImage: onlyAllFree ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(onlyAllFree ? Color.accentColor : Color.gray)
            }
            .buttonStyle(.plain)
        }
    }

    private var legend: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(ClassroomKind.order, id: \.self) { kind in
                    HStack(spacing: 4) {
                        Text(ClassroomKind.shortLabel(kind))
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(classroomKindColor(kind))
                            .frame(width: 16, height: 14)
                            .background(classroomKindColor(kind).opacity(0.20))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        Text(ClassroomKind.legendLabel(kind))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.08))
                        .frame(width: 16, height: 14)
                    Text("空闲")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func matrixTable(columns: [ClassroomColumn], rooms: [ClassroomRoom]) -> some View {
        ScrollView(.horizontal, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 1) {
                    HStack(spacing: 0) {
                        Text("教室")
                            .frame(width: 84, alignment: .leading)
                        Text("类型")
                            .frame(width: 42, alignment: .center)
                        Text("座位")
                            .frame(width: 34, alignment: .center)
                    }
                    ForEach(columns) { column in
                        VStack(spacing: 0) {
                            Text(column.dayLabel)
                                .lineLimit(1)
                            Text(column.sectionLabel)
                                .lineLimit(1)
                        }
                        .font(.system(size: 8))
                        .frame(width: 32, height: 32)
                    }
                }
                .font(.caption2.weight(.semibold))
                .background(Color.gray.opacity(0.10))

                ForEach(rooms.indices, id: \.self) { index in
                    let room = rooms[index]
                    HStack(spacing: 1) {
                        Text(room.name)
                            .font(.system(size: 9, weight: .medium))
                            .lineLimit(2)
                            .frame(width: 84, height: 32, alignment: .leading)
                        Text(room.roomType)
                            .font(.system(size: 8))
                            .lineLimit(1)
                            .frame(width: 42, height: 32)
                        Text(room.seats)
                            .font(.system(size: 8))
                            .lineLimit(1)
                            .frame(width: 34, height: 32)
                        ForEach(columns.indices, id: \.self) { columnIndex in
                            let cell = room.cells[safe: columnIndex] ?? []
                            cellView(cell)
                        }
                    }
                    .background(index.isMultiple(of: 2) ? Color.clear : Color.gray.opacity(0.035))
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(4)
        }
        .background(Color.gray.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.18))
        )
    }

    private func cellView(_ kinds: [String]) -> some View {
        Group {
            if let primary = kinds.first {
                Text(ClassroomKind.shortLabel(primary) + (kinds.count > 1 ? "+" : ""))
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(classroomKindColor(primary))
                    .frame(width: 32, height: 28)
                    .background(classroomKindColor(primary).opacity(0.20))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.gray.opacity(0.06))
                    .frame(width: 32, height: 28)
            }
        }
        .frame(width: 32, height: 32)
    }

    private var pager: some View {
        HStack(spacing: 10) {
            Button {
                roomPage = max(1, currentPage - 1)
            } label: {
                Label("上一页", systemImage: "chevron.left")
            }
            .disabled(currentPage <= 1)

            Spacer()

            Text("第 \(currentPage) / \(totalPages) 页")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                roomPage = min(totalPages, currentPage + 1)
            } label: {
                Label("下一页", systemImage: "chevron.right")
            }
            .disabled(currentPage >= totalPages)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.bottom, 8)
    }

    private func reload() {
        Task { @MainActor in
            if model.formOptions == nil {
                await model.start(app: app)
            } else {
                await model.query(app: app)
            }
        }
    }
}

@MainActor
struct ClassroomFilterSheet: View {
    @ObservedObject var model: ClassroomUsageViewModel
    let options: ClassroomFormOptions
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ClassroomFilters
    @State private var localError: String?
    let onApply: (ClassroomFilters) -> Void

    init(
        model: ClassroomUsageViewModel,
        options: ClassroomFormOptions,
        initial: ClassroomFilters,
        onApply: @escaping (ClassroomFilters) -> Void
    ) {
        self._model = ObservedObject(wrappedValue: model)
        self.options = options
        self._draft = State(initialValue: initial)
        self.onApply = onApply
    }

    private var sixColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 4), count: 6)
    }

    private var sevenColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    }

    private var modeBinding: Binding<String> {
        Binding(
            get: { draft.jyms },
            set: { newValue in
                draft.jyms = newValue
                if newValue == "1" {
                    if draft.startDate.isEmpty {
                        draft.startDate = classroomDateString(Date())
                    }
                    if draft.endDate.isEmpty {
                        draft.endDate = classroomDateString(Date())
                    }
                }
            }
        )
    }

    private var startDateBinding: Binding<Date> {
        Binding(
            get: { classroomDateFormatter.date(from: draft.startDate) ?? Date() },
            set: { draft.startDate = classroomDateString($0) }
        )
    }

    private var endDateBinding: Binding<Date> {
        Binding(
            get: { classroomDateFormatter.date(from: draft.endDate) ?? Date() },
            set: { draft.endDate = classroomDateString($0) }
        )
    }

    private var seatBinding: Binding<String> {
        Binding(
            get: { draft.rnrs },
            set: { draft.rnrs = String($0.filter { $0.isNumber }) }
        )
    }

    private var selectedWeeks: Set<String> {
        Set(classroomTokens(draft.selectZc))
    }

    private var selectedWeekdays: Set<String> {
        Set(classroomTokens(draft.selectXq))
    }

    private var selectedSections: Set<String> {
        Set(classroomTokens(draft.selectJc))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let localError {
                    Section {
                        Text(localError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("借用方式") {
                    Picker("借用方式", selection: modeBinding) {
                        Text("按周次借用").tag("0")
                        Text("按时间借用").tag("1")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    FilterSelectRow(
                        title: "学年学期",
                        options: options.terms,
                        selected: $draft.xnxqh
                    )

                    if draft.jyms == "0" {
                        FilterSelectRow(
                            title: "时间模式",
                            options: options.modes,
                            selected: $draft.kbjcmsid
                        )
                    }
                }

                Section("校区与教室") {
                    FilterSelectRow(
                        title: "校区",
                        options: options.campuses,
                        selected: Binding(
                            get: { draft.xqbh },
                            set: { value in
                                draft.xqbh = value
                                draft.jxqbh = ""
                                draft.jxlbh = ""
                                draft.jsbh = ""
                                refreshLinkedOptions()
                            }
                        )
                    )

                    FilterSelectRow(
                        title: "功能区",
                        options: model.areaOptions,
                        selected: Binding(
                            get: { draft.jxqbh },
                            set: { value in
                                draft.jxqbh = value
                                draft.jxlbh = ""
                                draft.jsbh = ""
                                refreshLinkedOptions()
                            }
                        )
                    )

                    FilterSelectRow(
                        title: "教学楼",
                        options: model.buildingOptions,
                        selected: Binding(
                            get: { draft.jxlbh },
                            set: { value in
                                draft.jxlbh = value
                                draft.jsbh = ""
                                refreshLinkedOptions()
                            }
                        )
                    )

                    FilterSelectRow(
                        title: "教室类型",
                        options: options.roomTypes,
                        selected: Binding(
                            get: { draft.jslx },
                            set: { value in
                                draft.jslx = value
                                draft.jsbh = ""
                                refreshLinkedOptions()
                            }
                        )
                    )

                    if draft.jyms == "0" {
                        FilterSelectRow(
                            title: "教室",
                            options: model.roomOptions,
                            selected: $draft.jsbh
                        )
                    }

                    FilterSelectRow(
                        title: "所属单位",
                        options: options.units,
                        selected: $draft.yx
                    )

                    FilterSelectRow(
                        title: "座位比较",
                        options: options.operators,
                        selected: $draft.bjfh
                    )

                    HStack {
                        Text("有效座位数")
                        Spacer()
                        TextField("不限", text: seatBinding)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                if draft.jyms == "0" {
                    Section {
                        HStack(spacing: 14) {
                            Button("本周") {
                                draft.selectZc = options.defaults.selectZc.isEmpty ? "1" : options.defaults.selectZc
                            }
                            Button("全选") {
                                draft.selectZc = (1...26).map(String.init).joined(separator: ",")
                            }
                            Button("清空") {
                                draft.selectZc = ""
                            }
                        }
                        .buttonStyle(.borderless)

                        LazyVGrid(columns: sixColumns, spacing: 4) {
                            ForEach(1...26, id: \.self) { week in
                                let key = String(week)
                                ClassroomChip(
                                    title: key,
                                    selected: selectedWeeks.contains(key)
                                ) {
                                    toggleWeek(key)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    } header: {
                        Text("周次（已选 \(selectedWeeks.count) 周）")
                    }
                } else {
                    Section("日期") {
                        DatePicker("开始日期", selection: startDateBinding, displayedComponents: .date)
                        DatePicker("结束日期", selection: endDateBinding, displayedComponents: .date)
                    }
                }

                if draft.jyms == "0" {
                    Section {
                        HStack(spacing: 14) {
                            Button("全选") {
                                draft.selectXq = (1...7).map(String.init).joined(separator: ",")
                            }
                            Button("清空") {
                                draft.selectXq = ""
                            }
                        }
                        .buttonStyle(.borderless)

                        LazyVGrid(columns: sevenColumns, spacing: 4) {
                            ForEach(1...7, id: \.self) { day in
                                let key = String(day)
                                ClassroomChip(
                                    title: classroomWeekdayShortLabels[day - 1],
                                    selected: selectedWeekdays.contains(key)
                                ) {
                                    toggleWeekday(key)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    } header: {
                        Text("星期（已选 \(selectedWeekdays.count) 天）")
                    }
                }

                Section {
                    HStack(spacing: 14) {
                        Button("全选") {
                            draft.selectJc = classroomSectionOptions.map { $0.value }.joined(separator: ",")
                        }
                        Button("清空") {
                            draft.selectJc = ""
                        }
                    }
                    .buttonStyle(.borderless)

                    LazyVGrid(columns: sixColumns, spacing: 4) {
                        ForEach(classroomSectionOptions.indices, id: \.self) { index in
                            let option = classroomSectionOptions[index]
                            ClassroomChip(
                                title: option.label,
                                selected: selectedSections.contains(option.value)
                            ) {
                                toggleSection(option.value)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text("节次（已选 \(selectedSections.count) 段）")
                }

                Section {
                    if model.linkedLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在加载功能区、教学楼和教室选项…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let linkedError = model.linkedError {
                        Text(linkedError)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Button("恢复默认筛选") {
                        draft = options.defaults
                        let current = draft
                        Task { @MainActor in
                            await model.refreshLinkedOptions(app: app, filter: current)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("教室筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("查询") {
                        apply()
                    }
                }
            }
            .task {
                await model.refreshLinkedOptions(app: app, filter: draft)
            }
        }
    }

    private func refreshLinkedOptions() {
        let current = draft
        Task { @MainActor in
            await model.refreshLinkedOptions(app: app, filter: current)
        }
    }

    private func toggleWeek(_ value: String) {
        var values = selectedWeeks
        if values.contains(value) {
            values.remove(value)
        } else {
            values.insert(value)
        }
        draft.selectZc = values.compactMap { Int($0) }.sorted().map(String.init).joined(separator: ",")
    }

    private func toggleWeekday(_ value: String) {
        var values = selectedWeekdays
        if values.contains(value) {
            values.remove(value)
        } else {
            values.insert(value)
        }
        draft.selectXq = values.compactMap { Int($0) }.sorted().map(String.init).joined(separator: ",")
    }

    private func toggleSection(_ value: String) {
        var values = selectedSections
        if values.contains(value) {
            values.remove(value)
        } else {
            values.insert(value)
        }
        draft.selectJc = classroomSectionOptions.map { $0.value }.filter { values.contains($0) }.joined(separator: ",")
    }

    private func validate() -> String? {
        if draft.xnxqh.trimmed.isEmpty { return "缺少学年学期，请重新加载" }
        if draft.selectJc.trimmed.isEmpty { return "请至少选择一个节次" }
        if draft.jyms == "0" {
            if draft.selectZc.trimmed.isEmpty { return "请至少选择一个周次" }
            if draft.selectXq.trimmed.isEmpty { return "请至少选择一个星期" }
        } else {
            guard let start = classroomDateFormatter.date(from: draft.startDate),
                  let end = classroomDateFormatter.date(from: draft.endDate) else {
                return "请选择起止日期"
            }
            if start > end { return "开始日期不能晚于结束日期" }
        }
        if !draft.rnrs.isEmpty, Int(draft.rnrs) == nil {
            return "有效座位数需填写整数"
        }
        return nil
    }

    private func apply() {
        if let error = validate() {
            localError = error
            return
        }
        localError = nil
        onApply(draft)
        dismiss()
    }
}

@MainActor
private struct ClassroomChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(selected ? Color.accentColor.opacity(0.18) : Color.gray.opacity(0.10))
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }
}
