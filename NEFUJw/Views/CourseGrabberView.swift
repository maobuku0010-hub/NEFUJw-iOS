import Foundation
import SwiftUI

// MARK: - 页面内抢课引擎控制

extension WebController {

    /// 由网页工具栏传入：是否选课中心页面、总开关与当前配置。
    func configureGrabber(isSelectCenter: Bool, enabled: Bool, config: GrabberConfig) {
        self.isSelectCenter = isSelectCenter
        grabberEnabled = enabled
        grabberConfig = config.normalized()
        guard isSelectCenter else { return }
        if enabled {
            installGrabberIfNeeded()
        } else {
            grabberEval("g.stop()")
        }
    }

    /// 配置变更后立即推送到页面内引擎。
    func setGrabberConfig(_ config: GrabberConfig) {
        grabberConfig = config.normalized()
        guard isSelectCenter, grabberEnabled else { return }
        pushGrabberConfig()
    }

    /// 页面每次加载完成后注入引擎并应用配置。
    func installGrabberIfNeeded() {
        guard isSelectCenter, grabberEnabled, let webView, webView.url != nil else { return }
        Task { @MainActor in
            _ = try? await webView.evaluateJavaScript(Scripts.courseGrabberEngine)
            guard self.isSelectCenter, self.grabberEnabled else { return }
            self.pushGrabberConfig()
        }
    }

    private func pushGrabberConfig() {
        let literal = Scripts.stringLiteral(grabberConfig.normalized().jsJSON())
        grabberEval("g.applyConfig(\(literal))")
    }

    private func grabberEval(_ body: String) {
        guard let webView else { return }
        let js = "(function(){var g=window.__NEFU_GRAB_NATIVE__; if(!g) return 'no-engine'; \(body); return 'ok';})()"
        Task { @MainActor in
            _ = try? await webView.evaluateJavaScript(js)
        }
    }

    func grabberStart() { grabberEval("g.start()") }
    func grabberStop() { grabberEval("g.stop()") }
    func grabberArm(at time: String) { grabberEval("g.arm(\(Scripts.stringLiteral(time)))") }
    func grabberCancelArm() { grabberEval("g.cancelArm()") }
    func grabberClearLog() { grabberEval("g.clearLog()") }
    func grabberConsumeAdds() { grabberEval("g.consumeAdds()") }
    func grabberConsumeNotices() { grabberEval("g.consumeNotices()") }

    func grabberSnapshot(since sequence: Int) async -> String? {
        guard let webView else { return nil }
        let js = "window.__NEFU_GRAB_NATIVE__ ? window.__NEFU_GRAB_NATIVE__.snapshot(\(sequence)) : null"
        do {
            let result = try await webView.evaluateJavaScript(js)
            return result as? String
        } catch {
            return nil
        }
    }
}

// MARK: - 状态模型

struct GrabberTargetState: Identifiable, Equatable {
    let code: String
    let teacher: String
    let done: Bool
    let lastMsg: String

    var id: String { code + "|" + teacher }
}

struct GrabberLogLine: Identifiable {
    let id = UUID()
    let seq: Int
    let time: String
    let type: String
    let text: String
}

struct GrabberRuntimeState: Equatable {
    var running = false
    var round = 0
    var busy = false
    var failRounds = 0
    var nextAt: Double = 0
    var armedAt: Double = 0
    var flashUntil: Double = 0
    var interval = 2000
    var lead = 800
    var targets: [GrabberTargetState] = []
}

// MARK: - 原生控制面板

@MainActor
struct CourseGrabberView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let controller: WebController

    @State private var config = GrabberConfig()
    @State private var intervalText = ""
    @State private var leadText = ""
    @State private var atTime = ""
    @State private var runtime = GrabberRuntimeState()
    @State private var logs: [GrabberLogLine] = []
    @State private var lastSeq = 0
    @State private var engineReady = false
    @State private var loadedConfig = false
    @State private var noticeBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                statusSection
                targetsSection
                categorySection
                parameterSection
                scheduleSection
                optionsSection
                controlSection
                logsSection
                infoSection
            }
            .navigationTitle("抢课助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onChange(of: config) { newValue in
                model.updateGrabberConfig(newValue)
                controller.setGrabberConfig(newValue)
            }
            .onChange(of: config.notify) { enabled in
                if enabled {
                    Task { _ = await GrabberNotifier.requestAuthorization() }
                }
            }
            .task {
                if !loadedConfig {
                    loadedConfig = true
                    config = model.grabberConfig
                    intervalText = String(config.interval)
                    leadText = String(config.lead)
                    controller.setGrabberConfig(config)
                    if config.notify {
                        _ = await GrabberNotifier.requestAuthorization()
                    }
                }
                await pollLoop()
            }
        }
        .presentationDetents([.large])
    }

    // MARK: 状态

    private var doneCount: Int {
        runtime.targets.filter { $0.done }.count
    }

    private var nowMs: Double {
        Date().timeIntervalSince1970 * 1000
    }

    private var isArmed: Bool {
        runtime.armedAt > nowMs
    }

    private var statusColor: Color {
        if !engineReady { return .orange }
        if runtime.flashUntil > nowMs { return .green }
        if runtime.running { return .accentColor }
        if isArmed { return .orange }
        return .secondary
    }

    private var statusText: String {
        if !engineReady { return "等待选课页面加载…" }
        if runtime.flashUntil > nowMs { return "🎉 选课成功！" }
        if runtime.running, runtime.busy {
            return "执行中 · 第\(runtime.round)轮 · \(doneCount)/\(runtime.targets.count) 已选"
        }
        if runtime.running {
            let left = max(0, (runtime.nextAt - nowMs) / 1000)
            let target = String(format: "%.1f", left)
            return "第\(runtime.round)轮 · \(doneCount)/\(runtime.targets.count) 已选 · 下一轮 \(target)s"
        }
        if isArmed {
            let left = max(0, Int((runtime.armedAt - nowMs) / 1000))
            return "⏰ 定时待命 · 剩余 \(left)s"
        }
        return "待机 · \(runtime.targets.count) 门目标"
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 10) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)
                Text(statusText)
                    .font(.subheadline)
                Spacer()
            }
            if !runtime.targets.isEmpty {
                ForEach(runtime.targets) { target in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: target.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(target.done ? Color.green : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(target.code + (target.teacher.isEmpty ? "" : " | \(target.teacher)"))
                                .font(.subheadline)
                            if !target.lastMsg.isEmpty {
                                Text(target.lastMsg)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let noticeBanner {
                HStack(spacing: 8) {
                    Image(systemName: "bell.fill")
                        .foregroundStyle(.green)
                    Text(noticeBanner)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("知道了") { self.noticeBanner = nil }
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
            }
        } header: {
            Text("状态")
        }
    }

    // MARK: 名单

    private var targetsSection: some View {
        Section {
            TextEditor(text: $config.targets)
                .font(.system(.footnote, design: .monospaced))
                .frame(minHeight: 90, maxHeight: 140)
                .scrollContentBackground(.hidden)
                .overlay(alignment: .topLeading) {
                    if config.targets.isEmpty {
                        Text("B00000000\nB00000000|教师关键字")
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
            Text("每行：课程编码 或 课程编码|教师。行序即优先级，编辑后立即生效；选课列表行尾的“⚡加入”会自动同步到这里。")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("特征名单")
        }
    }

    // MARK: 类别

    private var categorySection: some View {
        Section {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 92), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(GrabberCategory.allCases) { category in
                    let selected = config.cats.contains(category.rawValue)
                    Button {
                        var next = config
                        if selected {
                            next.cats.remove(category.rawValue)
                        } else {
                            next.cats.insert(category.rawValue)
                        }
                        config = next
                    } label: {
                        Text(category.name)
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(selected ? Color.accentColor.opacity(0.18) : Color.gray.opacity(0.12))
                            .foregroundStyle(selected ? Color.accentColor : Color.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            Text("扫描类别")
        }
    }

    // MARK: 参数

    private var parameterSection: some View {
        Section {
            HStack {
                Text("查询间隔（毫秒）")
                Spacer()
                TextField("2000", text: $intervalText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 96)
                    .onChange(of: intervalText) { value in
                        if let number = Int(value), (800...60000).contains(number) {
                            var next = config
                            next.interval = number
                            config = next
                        }
                    }
                    .onSubmit {
                        let number = Int(intervalText) ?? config.interval
                        let clamped = min(max(number, 800), 60000)
                        intervalText = String(clamped)
                        var next = config
                        next.interval = clamped
                        config = next
                    }
            }
            HStack {
                Text("提前量（毫秒）")
                Spacer()
                TextField("800", text: $leadText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 96)
                    .onChange(of: leadText) { value in
                        if let number = Int(value), (0...60000).contains(number) {
                            var next = config
                            next.lead = number
                            config = next
                        }
                    }
                    .onSubmit {
                        let number = Int(leadText) ?? config.lead
                        let clamped = min(max(number, 0), 60000)
                        leadText = String(clamped)
                        var next = config
                        next.lead = clamped
                        config = next
                    }
            }
        } header: {
            Text("参数")
        } footer: {
            Text("查询间隔最小 800 毫秒；提前量为定时开抢前开始轮询的时间。")
        }
    }

    // MARK: 定时

    private var scheduleSection: some View {
        Section {
            HStack(spacing: 8) {
                TextField("HH:mm 或 HH:mm:ss", text: $atTime)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("定时开抢") {
                    let value = atTime.trimmed
                    if value.isEmpty {
                        noticeBanner = "请先填写定时时间，如 13:00"
                    } else {
                        controller.grabberArm(at: value)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(runtime.running || isArmed || !engineReady)
            }
            Button("取消定时") {
                controller.grabberCancelArm()
            }
            .buttonStyle(.bordered)
            .disabled(!isArmed)
        } header: {
            Text("定时开抢")
        } footer: {
            Text("到点前按提前量开始预热轮询；请保持应用在前台并停留在此页面运行。")
        }
    }

    // MARK: 选项

    private var optionsSection: some View {
        Section {
            Toggle("选完自动停", isOn: $config.stopOnDone)
            Toggle("允许冲突", isOn: $config.conflict)
            Toggle("选课成功通知", isOn: $config.notify)
        } header: {
            Text("选项")
        } footer: {
            Text("“允许冲突”开启后，即使页面提示时间冲突也会继续提交。通知未获授权时将改为页面内提示。")
        }
    }

    // MARK: 控制

    private var controlSection: some View {
        Section {
            HStack(spacing: 10) {
                Button {
                    controller.grabberStart()
                } label: {
                    Label("开始抢课", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(runtime.running || !engineReady)

                Button {
                    controller.grabberStop()
                } label: {
                    Label("停止", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled((!runtime.running && !isArmed) || !engineReady)
            }
            Text("按设定间隔查询目标课程并提交；连续 5 轮查询失败自动停止。")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("控制")
        }
    }

    // MARK: 日志

    private var logsSection: some View {
        Section {
            if logs.isEmpty {
                Text("暂无日志")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(logs) { line in
                                Text("[\(line.time)] \(line.text)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(color(for: line.type))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                    .id(line.id)
                            }
                        }
                    }
                    .frame(height: 180)
                    .onChange(of: logs.count) { _ in
                        if let last = logs.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            Button("清空日志") {
                logs = []
                lastSeq = 0
                controller.grabberClearLog()
            }
            .disabled(logs.isEmpty)
        } header: {
            Text("运行日志")
        }
    }

    // MARK: 说明

    private var infoSection: some View {
        Section {
            Text("免责声明：此部分涉及教务接口调用，仅用于技术学习与交流，请勿用于正式选课环节；由此造成的一切后果由使用者本人自行承担，与开发者及本应用无关，并请遵守所在学校教务系统的使用规定。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func color(for type: String) -> Color {
        switch type {
        case "ok": return .green
        case "err": return .red
        case "warn": return .orange
        default: return .secondary
        }
    }

    // MARK: 轮询与状态合并

    private func pollLoop() async {
        while !Task.isCancelled {
            await pollOnce()
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
    }

    private func pollOnce() async {
        guard let raw = await controller.grabberSnapshot(since: lastSeq) else {
            engineReady = false
            return
        }
        guard let root = Parser.object(raw) else {
            engineReady = false
            return
        }
        engineReady = true

        if let state = root["state"] as? [String: Any] {
            let rawTargets = state["targets"] as? [[String: Any]] ?? []
            let targets = rawTargets.map { item in
                GrabberTargetState(
                    code: Parser.string(item["code"]),
                    teacher: Parser.string(item["teacher"]),
                    done: Parser.bool(item["done"]),
                    lastMsg: Parser.string(item["lastMsg"])
                )
            }
            runtime = GrabberRuntimeState(
                running: Parser.bool(state["running"]),
                round: Parser.int(state["round"]),
                busy: Parser.bool(state["busy"]),
                failRounds: Parser.int(state["failRounds"]),
                nextAt: Parser.double(state["nextAt"]),
                armedAt: Parser.double(state["armedAt"]),
                flashUntil: Parser.double(state["flashUntil"]),
                interval: Parser.int(state["interval"]),
                lead: Parser.int(state["lead"]),
                targets: targets
            )
        }

        if let rawLogs = root["logs"] as? [[String: Any]] {
            for item in rawLogs {
                logs.append(GrabberLogLine(
                    seq: Parser.int(item["seq"]),
                    time: Parser.string(item["time"]),
                    type: Parser.string(item["type"]),
                    text: Parser.string(item["text"])
                ))
            }
            if logs.count > 200 {
                logs.removeFirst(logs.count - 200)
            }
        }
        lastSeq = max(lastSeq, Parser.int(root["seq"]))

        if let rawAdds = root["adds"] as? [Any] {
            let adds = rawAdds.map { Parser.string($0) }.filter { !$0.isEmpty }
            if !adds.isEmpty {
                var merged = config.targets
                    .components(separatedBy: .newlines)
                    .filter { !$0.trimmed.isEmpty }
                for line in adds where !merged.contains(line) {
                    merged.append(line)
                }
                config.targets = merged.joined(separator: "\n")
                controller.grabberConsumeAdds()
            }
        }

        if let rawNotices = root["notices"] as? [[String: Any]], !rawNotices.isEmpty {
            for item in rawNotices {
                let title = Parser.string(item["title"])
                let body = Parser.string(item["body"])
                let shown = await GrabberNotifier.send(title: title, body: body)
                if !shown {
                    noticeBanner = "\(title)：\(body)"
                }
            }
            controller.grabberConsumeNotices()
        }
    }
}
