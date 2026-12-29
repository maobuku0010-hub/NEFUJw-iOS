import SwiftUI
import UIKit

// MARK: - 月课表

@MainActor
struct TimetableMonthView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var month: Date
    let onSelectDate: (Date) -> Void
    let onCourseTap: (Course) -> Void

    private let calendar = Calendar.current
    private let weekdaySymbols = ["一", "二", "三", "四", "五", "六", "日"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    init(
        month: Binding<Date>,
        onSelectDate: @escaping (Date) -> Void,
        onCourseTap: @escaping (Course) -> Void
    ) {
        _month = month
        self.onSelectDate = onSelectDate
        self.onCourseTap = onCourseTap
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                monthHeader
                calendarCard

                if orderedDays.isEmpty {
                    Text("本月暂无课节")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardBackground()
                } else {
                    monthSummary
                    ForEach(orderedDays, id: \.self) { day in
                        daySection(day)
                    }
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var startOfMonth: Date {
        let components = calendar.dateComponents([.year, .month], from: month)
        return calendar.date(from: components) ?? month
    }

    private var monthInterval: DateInterval? {
        calendar.dateInterval(of: .month, for: startOfMonth)
    }

    private var sessions: [TimetableSession] {
        guard let interval = monthInterval else { return [] }
        let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
        return model.timetableSessions(from: interval.start, to: lastDay, includeExams: true)
    }

    private var sessionsByDay: [Date: [TimetableSession]] {
        Dictionary(grouping: sessions) { DateUtil.startOfDay($0.date) }
    }

    private var orderedDays: [Date] {
        sessionsByDay.keys.sorted()
    }

    private var gridDays: [Date?] {
        guard let interval = monthInterval else { return [] }
        let first = interval.start
        let dayCount = calendar.range(of: .day, in: .month, for: first)?.count ?? 0
        let weekday = calendar.component(.weekday, from: first)
        let leading = (weekday + 5) % 7
        var cells = Array<Date?>(repeating: nil, count: leading)
        for offset in 0..<dayCount {
            cells.append(calendar.date(byAdding: .day, value: offset, to: first))
        }
        let remainder = cells.count % 7
        if remainder != 0 {
            cells.append(contentsOf: Array<Date?>(repeating: nil, count: 7 - remainder))
        }
        return cells
    }

    private var monthPeriodCount: Int {
        sessions.reduce(0) { $0 + $1.periodCount }
    }

    private var monthSubjectCount: Int {
        Set(sessions.map { $0.course.name }).count
    }

    private var monthHeader: some View {
        HStack(spacing: 10) {
            Button {
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("上一个月")

            Spacer(minLength: 4)

            VStack(spacing: 2) {
                Text(TimetableDateText.monthTitle(startOfMonth))
                    .font(.title3.bold())
                Text("点日期可打开该周课表")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Button {
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下一个月")

            Button("本月") {
                let now = Date()
                month = calendar.date(
                    from: calendar.dateComponents([.year, .month], from: now)
                ) ?? now
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("回到本月")
        }
    }

    private var calendarCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index])
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(gridDays.indices, id: \.self) { index in
                    if let date = gridDays[index] {
                        dayCell(date)
                    } else {
                        Color.clear
                            .frame(height: 58)
                    }
                }
            }

            Text("本月共 \(monthPeriodCount) 节 · \(monthSubjectCount) 门课；点日期可打开该周课表。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func dayCell(_ date: Date) -> some View {
        let daySessions = sessionsByDay[DateUtil.startOfDay(date)] ?? []
        let dayPeriods = daySessions.reduce(0) { $0 + $1.periodCount }
        let isToday = calendar.isDateInToday(date)
        let canOpen = model.timetableWeek(containing: date) != nil
        let colors = subjectColors(daySessions)
        let dayNumber = calendar.component(.day, from: date)

        return Button {
            onSelectDate(date)
        } label: {
            VStack(spacing: 2) {
                Text("\(dayNumber)")
                    .font(.caption.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color.accentColor : Color.primary)
                Spacer(minLength: 0)

                if !colors.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(Array(colors.prefix(3).indices), id: \.self) { index in
                            Circle()
                                .fill(colors[index])
                                .frame(width: 5, height: 5)
                        }
                        if colors.count > 3 {
                            Text("+")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("\(dayPeriods)节")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .top)
            .background(
                isToday
                    ? Color.accentColor.opacity(0.12)
                    : (daySessions.isEmpty ? Color.clear : Color.gray.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(
                        isToday ? Color.accentColor.opacity(0.55) : Color.gray.opacity(0.10),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(canOpen ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!canOpen)
        .accessibilityLabel(
            "\(TimetableDateText.dayTitle(date))，\(daySessions.isEmpty ? "无课" : "\(dayPeriods)节课")"
        )
        .accessibilityHint(canOpen ? "打开该周课表" : "")
    }

    private func subjectColors(_ sessions: [TimetableSession]) -> [Color] {
        var seen = Set<String>()
        var result: [Color] = []
        for session in sessions {
            let name = session.course.name
            guard seen.insert(name).inserted else { continue }
            result.append(TimetableCoursePalette.color(for: session.course))
        }
        return result
    }

    private var monthSummary: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("本月课节")
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            Text("共 \(monthPeriodCount) 节")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    private func daySection(_ day: Date) -> some View {
        let daySessions = sessionsByDay[day] ?? []
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(TimetableDateText.dayTitle(day))
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text("\(daySessions.reduce(0) { $0 + $1.periodCount }) 节")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)

            ForEach(daySessions) { session in
                TimetableSessionRow(session: session) {
                    onCourseTap(session.course)
                }
            }
        }
    }

    private func shiftMonth(_ delta: Int) {
        let base = startOfMonth
        guard let shifted = calendar.date(byAdding: .month, value: delta, to: base) else { return }
        month = calendar.date(from: calendar.dateComponents([.year, .month], from: shifted)) ?? shifted
    }
}

// MARK: - 年课表

@MainActor
struct TimetableYearView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var year: Date
    let onSelectMonth: (Date) -> Void

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    init(year: Binding<Date>, onSelectMonth: @escaping (Date) -> Void) {
        _year = year
        self.onSelectMonth = onSelectMonth
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                yearHeader
                yearSummary
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(1...12, id: \.self) { month in
                        monthCard(month)
                    }
                }
                Text("点月份查看该月课节；进度按已完成课节计算。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var yearValue: Int {
        calendar.component(.year, from: year)
    }

    private var yearStart: Date {
        calendar.date(from: DateComponents(year: yearValue, month: 1, day: 1)) ?? year
    }

    private var yearEnd: Date {
        calendar.date(from: DateComponents(year: yearValue, month: 12, day: 31)) ?? year
    }

    private var yearSessions: [TimetableSession] {
        model.timetableSessions(from: yearStart, to: yearEnd, includeExams: true)
    }

    private var yearPeriodCount: Int {
        yearSessions.reduce(0) { $0 + $1.periodCount }
    }

    private var yearSubjectCount: Int {
        Set(yearSessions.map { $0.course.name }).count
    }

    private var yearHeader: some View {
        HStack(spacing: 10) {
            Button {
                shiftYear(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("上一年")

            Spacer(minLength: 4)
            Text(TimetableDateText.yearTitle(yearStart))
                .font(.title3.bold())
            Spacer(minLength: 4)

            Button {
                shiftYear(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下一年")

            Button("今年") {
                let currentYear = calendar.component(.year, from: Date())
                year = calendar.date(from: DateComponents(year: currentYear, month: 1, day: 1)) ?? Date()
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("回到今年")
        }
    }

    private var yearSummary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(yearValue) 年课节总览")
                .font(.subheadline.weight(.semibold))
            Text("共 \(yearPeriodCount) 节 · \(yearSubjectCount) 门课；点月份查看该月课节。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func monthCard(_ month: Int) -> some View {
        let monthDate = calendar.date(from: DateComponents(year: yearValue, month: month, day: 1)) ?? yearStart
        let sessions = yearSessions.filter { calendar.component(.month, from: $0.date) == month }
        let periods = sessions.reduce(0) { $0 + $1.periodCount }
        let subjectCount = Set(sessions.map { $0.course.name }).count
        let now = Date()
        let completed = sessions.reduce(0) { $0 + $1.completedPeriods(asOf: now) }
        let progress = periods > 0 ? Double(completed) / Double(periods) : 0
        let currentComponents = calendar.dateComponents([.year, .month], from: now)
        let isCurrent = (currentComponents.year ?? 0) == yearValue
            && (currentComponents.month ?? 0) == month

        return Button {
            onSelectMonth(monthDate)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(month)月")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 2)
                    if isCurrent {
                        Text("本月")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tint)
                    }
                }
                Text("\(periods) 节")
                    .font(.title3.bold())
                Text("\(subjectCount) 门课")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                TimetableProgressBar(value: progress, tint: .accentColor)
                    .padding(.top, 2)
                Text(periods > 0 ? "已完成 \(Int((progress * 100).rounded()))%" : "暂无课节")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isCurrent ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(sessions.isEmpty ? 0.65 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(yearValue)年\(month)月，\(periods)节，\(subjectCount)门课")
        .accessibilityHint("查看该月课节")
    }

    private func shiftYear(_ delta: Int) {
        guard let shifted = calendar.date(from: DateComponents(year: yearValue + delta, month: 1, day: 1)) else {
            return
        }
        year = shifted
    }
}

// MARK: - 进度

@MainActor
struct TimetableProgressView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedKind: TimetableProgressLevelKind = .week
    @State private var now = Date()

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 2)

    init() {}

    var body: some View {
        let levels = model.timetableProgressLevels(now: now)
        let selected = levels.first(where: { $0.kind == selectedKind }) ?? levels.first

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text("按当前时间统计已完成节次；考试不计入课程进度。本日、本周、本月按实际日期统计，本学期按所选学期统计。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)

                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(levels) { level in
                        levelCard(level, isSelected: level.kind == selectedKind)
                    }
                }

                if let selected {
                    selectedDetail(selected)
                }

                if selectedKind != .semester,
                   !model.homeTerm.isEmpty,
                   model.ttTerm != model.homeTerm {
                    NoticeBanner(
                        text: "当前查看的不是本学期课表；本日、本周、本月按实际日期统计，可能没有课程。",
                        systemImage: "calendar.badge.exclamationmark",
                        tint: .orange
                    )
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { break }
                now = Date()
            }
        }
    }

    private func levelCard(_ level: TimetableProgressLevel, isSelected: Bool) -> some View {
        Button {
            selectedKind = level.kind
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(level.title)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 2)
                    Text(level.percentText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                }
                TimetableProgressBar(
                    value: level.progress,
                    tint: isSelected ? Color.accentColor : Color.gray.opacity(0.45)
                )
                Text("已完成 \(level.completedPeriods) / \(level.totalPeriods) 节")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
            .background(
                isSelected ? Color.accentColor.opacity(0.10) : Color(uiColor: .secondarySystemBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(level.title)，已完成\(level.completedPeriods)节，共\(level.totalPeriods)节"
        )
    }

    private func selectedDetail(_ level: TimetableProgressLevel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("按科目 · \(level.title)")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(level.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("全部课程")
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 8)
                Text("已完成 \(level.completedPeriods) / \(level.totalPeriods) 节")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            TimetableProgressBar(value: level.progress, tint: .accentColor)

            if level.subjects.isEmpty {
                Text("这个时段没有课程安排。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            } else {
                Divider()
                ForEach(level.subjects) { subject in
                    subjectRow(subject)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func subjectRow(_ subject: TimetableProgressSubject) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(subject.name)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("已完成 \(subject.completedPeriods) / \(subject.totalPeriods) 节")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            TimetableProgressBar(value: subject.progress, tint: .accentColor)
            if subject.remainingPeriods > 0 {
                Text("还剩 \(subject.remainingPeriods) 节")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("已完成")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 共用组件

struct TimetableProgressBar: View {
    let value: Double
    var tint: Color = .accentColor

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(value, 0), 1)
            let barWidth = max(proxy.size.width * CGFloat(clamped), clamped > 0 ? CGFloat(5) : CGFloat(0))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.16))
                Capsule()
                    .fill(tint)
                    .frame(width: barWidth)
            }
        }
        .frame(height: 7)
        .animation(.easeInOut(duration: 0.25), value: value)
    }
}

@MainActor
struct TimetableSessionRow: View {
    let session: TimetableSession
    let onTap: () -> Void

    private var color: Color {
        TimetableCoursePalette.color(for: session.course)
    }

    private var meta: String {
        let parts = [session.course.teacher, session.course.room].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 9) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color)
                    .frame(width: 3)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(session.periodLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(color)
                        if !session.course.room.isEmpty {
                            Text(session.course.room)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Text(session.course.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 3)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(TimetableDateText.dayTitle(session.date)) \(session.periodLabel) \(session.course.name)")
    }
}
