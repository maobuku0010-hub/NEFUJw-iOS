import Foundation
import SwiftUI

enum MainTab: Hashable {
    case timetable
    case exams
    case grades
    case tools
    case settings
}

enum PortalCategory: String, CaseIterable, Identifiable {
    case cultivation = "培养服务"
    case exams = "考试成绩"
    case enrollment = "学籍毕业"
    case practice = "实践实验"
    case minor = "辅修管理"
    case exchange = "交流申请"
    case micro = "微专业管理"
    case other = "其他"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .cultivation: return "graduationcap"
        case .exams: return "pencil.and.list.clipboard"
        case .enrollment: return "person.text.rectangle"
        case .practice: return "flask"
        case .minor: return "book.closed"
        case .exchange: return "arrow.left.arrow.right"
        case .micro: return "sparkles"
        case .other: return "ellipsis.circle"
        }
    }
}

enum PortalRoute {
    case tab(MainTab)
    case courseScores
    case trainingPlan
    case officialPlanPreview
    case studentCard
    case selectionResults
    case graduateTimetable
    case courseInfo
    case graduationQuery
    case academicProgress
    case makeupQuery
    case classroomUsage
    case legacyTimetable
    case browser
    case unavailable
}

struct PortalMenuItem: Identifiable {
    let id: String
    let category: PortalCategory
    let group: String
    let title: String
    let path: String
    let route: PortalRoute
    let isWrite: Bool
    let symbol: String

    var isNative: Bool {
        switch route {
        case .tab, .courseScores, .trainingPlan, .officialPlanPreview, .studentCard, .selectionResults, .graduateTimetable, .courseInfo, .graduationQuery, .academicProgress, .makeupQuery, .classroomUsage, .legacyTimetable:
            return true
        case .browser, .unavailable:
            return false
        }
    }
}

enum PortalCatalog {
    static let items: [PortalMenuItem] = [
        PortalMenuItem(id: "NEW_XSD_PYGL_PYFA_PYFAYL", category: .cultivation, group: "培养方案", title: "培养方案预览", path: "/jsxsd/pyfa/pyfapdf_query", route: .officialPlanPreview, isWrite: false, symbol: "doc.richtext"),
        PortalMenuItem(id: "NEW_XSD_PYGL_PYFA_ZXJH", category: .cultivation, group: "培养方案", title: "教学执行计划", path: "/jsxsd/pyfa/pyfa_query", route: .trainingPlan, isWrite: false, symbol: "list.bullet.rectangle"),
        PortalMenuItem(id: "NEW_XSD_PYGL_WDKB_XQLLKB", category: .cultivation, group: "我的课表", title: "个人课表查询", path: "/jsxsd/xskb/xskb_list.do", route: .tab(.timetable), isWrite: false, symbol: "calendar"),
        PortalMenuItem(id: "NEW_XSD_PYGL_WDKB_YJSKBCX", category: .cultivation, group: "我的课表", title: "研究生课表查询", path: "/jsxsd/kbxx/yjskbcx", route: .graduateTimetable, isWrite: false, symbol: "calendar.badge.clock"),
        PortalMenuItem(id: "NEW_XSD_PYGL_WDKB_GLKBCX", category: .cultivation, group: "我的课表", title: "各类课表查询", path: "/jsxsd/view/kbxx/kbcx/llsykb_frm.jsp", route: .legacyTimetable, isWrite: false, symbol: "tablecells"),
        PortalMenuItem(id: "NEW_XSD_PYGL_XKGL_NXSXKZX", category: .cultivation, group: "选课管理", title: "学生选课中心", path: "/jsxsd/xsxk/xklc_list", route: .browser, isWrite: true, symbol: "square.and.pencil"),
        PortalMenuItem(id: "NEW_XSD_PYGL_XKGL_XSXKJGCX", category: .cultivation, group: "选课管理", title: "选课结果查询", path: "/jsxsd/xkgl/xsxkjgcx", route: .selectionResults, isWrite: false, symbol: "checklist"),
        PortalMenuItem(id: "NEW_XSD_PYGL_XKGL_KKKCCX", category: .cultivation, group: "选课管理", title: "开课课程信息查询", path: "/jsxsd/xkgl/kkkcxxQuery", route: .courseInfo, isWrite: false, symbol: "book"),
        PortalMenuItem(id: "NEW_XSD_PYGL_XKGL_JSJYSQ", category: .cultivation, group: "日常管理", title: "教室使用情况", path: "/jsxsd/kbxx/jsjy_query", route: .classroomUsage, isWrite: false, symbol: "mappin.and.ellipse"),
        PortalMenuItem(id: "NEW_XSD_ZDDS_XZDS", category: .cultivation, group: "指导导师", title: "指导导师选择", path: "/jsxsd/xsks/zdds_query_10225", route: .browser, isWrite: true, symbol: "person.2"),
        PortalMenuItem(id: "NEW_XSD_KSBM_WDKS_KSAPCX", category: .exams, group: "我的考试", title: "考试安排查询", path: "/jsxsd/xsks/xsksap_query", route: .tab(.exams), isWrite: false, symbol: "pencil.and.list.clipboard"),
        PortalMenuItem(id: "NEW_XSD_XJCJ_WDCJ_KCCJCX", category: .exams, group: "我的成绩", title: "课程成绩查询", path: "/jsxsd/kscj/cjcx_frm", route: .courseScores, isWrite: false, symbol: "chart.bar.doc.horizontal"),
        PortalMenuItem(id: "NEW_XSD_XJCJ_WDCJ_GCCJCX", category: .exams, group: "我的成绩", title: "过程成绩查询", path: "/jsxsd/kscj/xsgccj_query", route: .tab(.grades), isWrite: false, symbol: "chart.line.uptrend.xyaxis"),
        PortalMenuItem(id: "NEW_XSD_KSBM_CJGL_SHKSBM", category: .exams, group: "我的申请", title: "普通话报名", path: "/jsxsd/xsdjks/xsdjks_list", route: .browser, isWrite: true, symbol: "mic"),
        PortalMenuItem(id: "NEW_XSD_XJCJ_WDCJ_CJRD", category: .exams, group: "我的申请", title: "成绩认定申请", path: "/jsxsd/kscj/cjrd_list", route: .browser, isWrite: true, symbol: "checkmark.seal"),
        PortalMenuItem(id: "NEW_XSD_KSBM_CJGL_BKBM", category: .exams, group: "补重管理", title: "学生补考查询", path: "/jsxsd/kscj/bkbm_query", route: .makeupQuery, isWrite: false, symbol: "arrow.clockwise.circle"),
        PortalMenuItem(id: "NEW_XSD_KSBM_CJGL_CXBMXK", category: .exams, group: "补重管理", title: "重修报名选课", path: "/jsxsd/kscj/cxbmxk_query", route: .browser, isWrite: true, symbol: "arrow.triangle.2.circlepath"),
        PortalMenuItem(id: "NEW_XSD_XJCJ_XJGL_XJKP", category: .enrollment, group: "学籍管理", title: "学籍卡片查看", path: "/jsxsd/grxx/xsxx", route: .studentCard, isWrite: false, symbol: "person.text.rectangle"),
        PortalMenuItem(id: "NEW_XSD_XJCJ_XJGL_XXWCQKTX", category: .enrollment, group: "学业达成情况", title: "学业完成情况", path: "/jsxsd/xxwcqk/xxwcqk_idxOntx.do", route: .academicProgress, isWrite: false, symbol: "chart.pie"),
        PortalMenuItem(id: "NEW_XSD_XJCJ_XJGL_BYQKCX", category: .enrollment, group: "毕业管理", title: "毕业情况查询", path: "/jsxsd/xxwcqk/byqkcx.do", route: .graduationQuery, isWrite: false, symbol: "graduationcap"),
        PortalMenuItem(id: "NEW_XSD_SJHJ_CXXF_SB", category: .practice, group: "创新学分", title: "创新学分申报", path: "/jsxsd/pyfa/cxxfsb_query", route: .browser, isWrite: true, symbol: "sparkles"),
        PortalMenuItem(id: "NEW_XSD_SJHJ_SYJX_SYYYGL", category: .practice, group: "实验教学", title: "实验预约管理", path: "/jsxsd/syjx/syyy_find.do", route: .browser, isWrite: true, symbol: "flask"),
        PortalMenuItem(id: "NEW_XSD_PYGL_FXGL_FXBM", category: .minor, group: "辅修管理", title: "辅修报名管理", path: "/jsxsd/fxgl/fxbmxx_query", route: .browser, isWrite: true, symbol: "book.closed"),
        PortalMenuItem(id: "NEW_XSD_JLSQ_CJTJ", category: .exchange, group: "交流申请", title: "成绩提交管理", path: "/jsxsd/jlsgl/jlcjtj_find.do", route: .browser, isWrite: true, symbol: "tray.and.arrow.up"),
        PortalMenuItem(id: "NEW_XSD_JLSQ_JLCJTH", category: .exchange, group: "交流申请", title: "交流成绩替换", path: "/jsxsd/view/project/10225/jls/cjth_main.jsp", route: .browser, isWrite: true, symbol: "arrow.left.arrow.right"),
        PortalMenuItem(id: "NEW_XSD_WZYGL_WZYGL_WZYBMGL", category: .micro, group: "微专业管理", title: "微专业报名管理", path: "/jsxsd/xswzy/wzybmxx_query", route: .browser, isWrite: true, symbol: "star"),
        PortalMenuItem(id: "NEW_XSD_WDZM_GGLY_XXTZ", category: .other, group: "系统功能暂未开放", title: "通知公告", path: "/jsxsd/ggly/xxtz_query", route: .unavailable, isWrite: false, symbol: "bell"),
        PortalMenuItem(id: "NEW_XSD_WDZM_GRXX_XGMM", category: .other, group: "账号", title: "修改密码", path: "/jsxsd/grsz/grsz_xgmm", route: .browser, isWrite: true, symbol: "lock.rotation")
    ]

    static func items(in category: PortalCategory) -> [PortalMenuItem] {
        items.filter { $0.category == category }
    }

    /// 暂时仍走浏览器的只读功能；全部原生化后自动为空。
    static var browserFallbackReadOnlyTitles: [String] {
        items.filter { item in
            guard !item.isWrite else { return false }
            if case .browser = item.route { return true }
            return false
        }.map(\.title)
    }

    /// 原生“各类课表查询”中按时间查询的高级筛选说明。
    static let legacyTimeBrowserNote = "“各类课表查询”的按时间查询已支持原生（学期、周次、星期、节次、课程名称）；院系、专业、教室等高级筛选仍可通过旧版网页版完成。"
}

@MainActor
struct PortalFunctionsView: View {
    @Binding var selectedTab: MainTab
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    init(selectedTab: Binding<MainTab>) {
        _selectedTab = selectedTab
    }

    var body: some View {
        List {
            ForEach(PortalCategory.allCases) { category in
                let items = PortalCatalog.items(in: category)
                if !items.isEmpty {
                    Section {
                        ForEach(items) { item in
                            row(for: item)
                        }
                    } header: {
                        Label(category.rawValue, systemImage: category.symbol)
                    }
                }
            }

            Section {
                Text("查询、查看类功能在应用内以手机界面展示；选课、报名、申请等会修改教务数据的操作会使用系统默认浏览器打开，浏览器内可能需要单独登录教务系统。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !PortalCatalog.browserFallbackReadOnlyTitles.isEmpty {
                    Text("只读功能中的“\(PortalCatalog.browserFallbackReadOnlyTitles.joined(separator: "、"))”目前仍使用系统浏览器打开，后续会继续补齐原生页面。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(PortalCatalog.legacyTimeBrowserNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("说明")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("全部教务功能")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func row(for item: PortalMenuItem) -> some View {
        switch item.route {
        case .tab(let tab):
            Button {
                switchToTab(tab)
            } label: {
                PortalMenuRow(item: item, badge: "原生", trailing: .chevron)
            }
            .buttonStyle(.plain)

        case .browser:
            Button {
                openURL(WebSession.url(path: item.path))
            } label: {
                PortalMenuRow(item: item, badge: "浏览器", trailing: .external)
            }
            .buttonStyle(.plain)

        case .unavailable:
            PortalMenuRow(item: item, badge: "未开放", trailing: .none)
                .opacity(0.65)

        case .courseScores, .trainingPlan, .officialPlanPreview, .studentCard, .selectionResults, .graduateTimetable, .courseInfo, .graduationQuery, .academicProgress, .makeupQuery, .classroomUsage, .legacyTimetable:
            NavigationLink {
                destination(for: item)
            } label: {
                PortalMenuRow(item: item, badge: "原生", trailing: .none)
            }
        }
    }

    @ViewBuilder
    private func destination(for item: PortalMenuItem) -> some View {
        switch item.route {
        case .courseScores:
            CourseScoreView()
        case .trainingPlan:
            TrainingPlanView()
        case .officialPlanPreview:
            OfficialPlanPreviewView()
        case .studentCard:
            StudentCardView()
        case .selectionResults:
            SelectionResultsView()
        case .graduateTimetable:
            GraduateTimetableQueryView()
        case .courseInfo:
            CourseInfoQueryView()
        case .graduationQuery:
            GraduationQueryView()
        case .academicProgress:
            AcademicProgressView()
        case .makeupQuery:
            MakeupQueryView()
        case .classroomUsage:
            ClassroomUsageView()
        case .legacyTimetable:
            LegacyTimetableView()
        default:
            EmptyView()
        }
    }

    private func switchToTab(_ tab: MainTab) {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            selectedTab = tab
        }
    }
}

enum PortalRowTrailing {
    case none
    case chevron
    case external
}

@MainActor
struct PortalMenuRow: View {
    let item: PortalMenuItem
    let badge: String
    let trailing: PortalRowTrailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.11))
                .clipShape(RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.body)
                    Text(badge)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(item.isNative ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.gray.opacity(0.12))
                        .clipShape(Capsule())
                }
                Text(item.group)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            switch trailing {
            case .none:
                EmptyView()
            case .chevron:
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            case .external:
                Image(systemName: "arrow.up.right.square")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
