import Foundation
import SwiftUI

struct GraduationRecord: Identifiable {
    let id: String
    let fields: [(label: String, value: String)]
    let hasDegreeApplication: Bool
}

@MainActor
final class GraduationQueryViewModel: ObservableObject {
    @Published var records: [GraduationRecord] = []
    @Published var loading = false
    @Published var hasLoaded = false
    @Published var error: String?

    func load(app: AppModel) async {
        guard !loading else { return }
        loading = true
        error = nil
        records = []
        defer {
            loading = false
            hasLoaded = true
        }

        guard await app.prepareRequest() else {
            error = app.loginMessage.isEmpty ? "请先登录教务系统" : app.loginMessage
            return
        }
        var api = URLComponents(string: WebSession.base + "/jsxsd/xxwcqk/byqkcx.do")
        api?.queryItems = [
            URLQueryItem(name: "initType", value: "toData"),
            URLQueryItem(name: "pageNum", value: "1"),
            URLQueryItem(name: "pageSize", value: "100")
        ]
        guard let apiURL = api?.url,
              let response = await app.session.fetchText(url: apiURL, base: WebSession.graduationQueryURL) else {
            error = "毕业情况加载失败，请检查网络后重试"
            return
        }
        if response.isLogin {
            app.loggedIn = false
            app.sessionExpired = true
            error = "登录会话已失效，请重新登录"
            return
        }
        guard response.status == 200,
              let root = Parser.object(response.text),
              let rawItems = (root["data"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else {
            error = response.error.isEmpty ? "毕业情况解析失败" : response.error
            return
        }

        records = rawItems.enumerated().compactMap { item -> GraduationRecord? in
            let row = item.element
            let index = item.offset
            func value(_ key: String) -> String { Parser.string(row[key]) }
            var fields: [(label: String, value: String)] = []
            func add(_ label: String, _ key: String) {
                let v = value(key)
                if !v.isEmpty { fields.append((label, v)) }
            }
            add("学号", "xh")
            add("姓名", "xm")
            add("班级", "bjmc")
            add("毕业届别", "byjb")
            add("毕业类型", "vbylxjg")
            add("毕业结论", "byshjlmc")
            add("毕业审核结果", "vbyshjg")
            add("学位审核结果", "vxwshjg")
            add("毕业时间", "byrq")
            add("毕业证书编号", "byzh")
            return GraduationRecord(
                id: "graduation-\(index)-\(value("xh"))-\(value("byjb"))",
                fields: fields,
                hasDegreeApplication: value("xwshjgid") == "1"
            )
        }
    }
}

@MainActor
struct GraduationQueryView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.openURL) private var openURL
    @StateObject private var model = GraduationQueryViewModel()

    var body: some View {
        Group {
            if model.records.isEmpty {
                if model.loading || !model.hasLoaded {
                    LoadingState("正在加载毕业情况…")
                } else if let error = model.error {
                    ErrorState(message: error) {
                        reload()
                    }
                } else {
                    EmptyState(
                        "暂无可查询的毕业情况",
                        systemImage: "graduationcap",
                        message: "当前账号不是当前毕业届别，或不在毕业情况查询时间范围内。"
                    )
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.records) { record in
                            graduationCard(record)
                        }
                    }
                    .padding(12)
                }
                .refreshable {
                    await model.load(app: app)
                }
            }
        }
        .navigationTitle("毕业情况查询")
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
                    .accessibilityLabel("刷新毕业情况")
                }
            }
        }
        .task {
            await model.load(app: app)
        }
    }

    private func graduationCard(_ record: GraduationRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("毕业情况")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(record.fields.indices, id: \.self) { index in
                    InfoRow(label: record.fields[index].label, value: record.fields[index].value)
                }
            }

            if record.hasDegreeApplication {
                Button("打印学士学位申请表") {
                    openURL(WebSession.url(path: "/jsxsd/xxwcqk/byqkcx_dy.do"))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func reload() {
        Task { @MainActor in
            await model.load(app: app)
        }
    }
}
