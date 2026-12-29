import SwiftUI

/// 门户只读表格中的一行记录，用卡片形式在手机上展示。
struct PortalRecord: Identifiable {
    let id: String
    let title: String
    let fields: [(label: String, value: String)]
}

@MainActor
struct PortalRecordCard: View {
    let record: PortalRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(record.title.isEmpty ? "记录" : record.title)
                .font(.headline)
                .multilineTextAlignment(.leading)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(record.fields.indices, id: \.self) { index in
                    InfoRow(label: record.fields[index].label, value: record.fields[index].value)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

/// 可搜索的长下拉选项选择器（专业、班级等）。
@MainActor
struct PortalOptionPickerView: View {
    let title: String
    let options: [TermOption]
    @Binding var selected: String
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    init(title: String, options: [TermOption], selected: Binding<String>) {
        self.title = title
        self.options = options
        self._selected = selected
    }

    private var filteredOptions: [TermOption] {
        if search.trimmed.isEmpty { return options }
        return options.filter {
            $0.label.localizedCaseInsensitiveContains(search)
                || $0.value.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        List {
            Section {
                Button {
                    selected = ""
                    dismiss()
                } label: {
                    HStack {
                        Text("全部")
                        Spacer()
                        if selected.isEmpty {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }

                ForEach(filteredOptions) { option in
                    Button {
                        selected = option.value
                        dismiss()
                    } label: {
                        HStack {
                            Text(option.label.isEmpty ? option.value : option.label)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            if option.value == selected {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } footer: {
                if filteredOptions.isEmpty {
                    Text("没有匹配的选项")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "搜索")
    }
}

extension AppModel {
    /// 已加载页面中可复用的教务学期选项；选课结果、课表查询等新页面共用。
    var portalTermOptions: [TermOption] {
        if let terms = timetable?.terms, !terms.isEmpty { return terms }
        if let terms = courseScore?.terms, !terms.isEmpty { return terms }
        if let terms = exam?.terms, !terms.isEmpty { return terms }
        if let terms = trainingPlan?.terms, !terms.isEmpty { return terms }
        if !homeTerm.isEmpty {
            return [TermOption(value: homeTerm, label: homeTerm)]
        }
        return []
    }
}
