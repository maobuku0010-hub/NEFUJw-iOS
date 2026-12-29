import SwiftUI

@MainActor
struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.disclaimerAgreed {
                MainTabView()
            } else {
                DisclaimerView()
            }
        }
        .task(id: model.disclaimerAgreed) {
            if model.disclaimerAgreed {
                await model.startup()
            }
        }
    }
}

@MainActor
struct MainTabView: View {
    @State private var selectedTab: MainTab = .timetable

    var body: some View {
        TabView(selection: $selectedTab) {
            TimetableView()
                .tabItem { Label("课表", systemImage: "calendar") }
                .tag(MainTab.timetable)
            ExamView()
                .tabItem { Label("考试", systemImage: "pencil.and.list.clipboard") }
                .tag(MainTab.exams)
            GradeView()
                .tabItem { Label("成绩", systemImage: "chart.bar.doc.horizontal") }
                .tag(MainTab.grades)
            ToolsView(selectedTab: $selectedTab)
                .tabItem { Label("工具", systemImage: "wrench.and.screwdriver") }
                .tag(MainTab.tools)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
                .tag(MainTab.settings)
        }
    }
}

@MainActor
struct DisclaimerView: View {
    @EnvironmentObject private var model: AppModel

    private let points: [String] = [
        "功能原理：本应用仅通过解析教务系统网页的 DOM 结构展示课表、考试、成绩等信息，所有数据均来自教务系统页面本身的呈现。",
        "隐私保护：账号密码仅使用系统 Keychain 加密保存在本机（ThisDeviceOnly），不上传、不共享给任何第三方服务器。",
        "使用性质：本应用为第三方个人开发的学习交流作品，与学校及教务系统官方无关，仅供交流学习，请勿用于商业用途。",
        "风险提示：使用本应用产生的任何后果由使用者自行承担。若不同意上述内容，请不要使用本应用。"
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)
                Text("免责声明")
                    .font(.largeTitle.bold())
                Text("欢迎使用林大教务 iOS。在开始使用前，请阅读并同意以下声明：")
                    .font(.body)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(points, id: \.self) { point in
                        Text("• " + point)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button {
                    model.agreeDisclaimer()
                } label: {
                    Text("同意并继续")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)

                Text("本工程灵感与页面结构思路来自安卓版 NEFUJwApp（kkkank/NEFUJwApp），为独立实现。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}
