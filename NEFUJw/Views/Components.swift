import SwiftUI
import UIKit

// MARK: - 通用组件

/// 胶囊形下拉选择（学期 / 校区 / 周次等）。
@MainActor
struct OptionMenu: View {
    let title: String
    let options: [TermOption]
    let selected: String
    var disabled: Bool = false
    let onSelect: (String) -> Void

    private var currentLabel: String {
        if let option = options.first(where: { $0.value == selected }), !option.label.isEmpty {
            return option.label
        }
        return title
    }

    var body: some View {
        Menu {
            if options.isEmpty {
                Button("暂无可选项") {}
                    .disabled(true)
            } else {
                ForEach(options) { option in
                    Button {
                        onSelect(option.value)
                    } label: {
                        if option.value == selected {
                            Label(option.label.isEmpty ? option.value : option.label, systemImage: "checkmark")
                        } else {
                            Text(option.label.isEmpty ? option.value : option.label)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(currentLabel)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.gray.opacity(0.14))
            .clipShape(Capsule())
        }
        .disabled(disabled || options.isEmpty)
    }
}

/// 提示条：缓存提示、错误、登录失效等。
@MainActor
struct NoticeBanner: View {
    let text: String
    var systemImage: String = "info.circle"
    var tint: Color = .orange
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(tint.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }
}

@MainActor
struct LoadingState: View {
    let text: String

    init(_ text: String = "正在加载…") {
        self.text = text
    }

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

@MainActor
struct EmptyState: View {
    let title: String
    let systemImage: String
    let message: String

    init(_ title: String, systemImage: String = "tray", message: String = "") {
        self.title = title
        self.systemImage = systemImage
        self.message = message
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            if !message.isEmpty {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 48)
    }
}

@MainActor
struct ErrorState: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32))
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
            Button("重试", action: onRetry)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 44)
    }
}

@MainActor
struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 68, alignment: .leading)
            Text(value)
                .font(.subheadline)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
}

@MainActor
struct StatCardView: View {
    let label: String
    let value: String
    var detail: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "—" : value)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if !detail.isEmpty {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 118, alignment: .leading)
        .padding(12)
        .background(Color.gray.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

extension View {
    /// 统一卡片背景。
    func cardBackground() -> some View {
        self
            .padding(14)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
