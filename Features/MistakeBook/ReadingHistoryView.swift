import SwiftUI

struct ReadingHistoryView: View {
    let entries: [ReadingHistoryEntry]

    var body: some View {
        List {
            ForEach(ReadingHistoryEntry.days(entries)) { day in
                Section(day.id.formatted(date: .long, time: .omitted)) {
                    ForEach(day.entries) { entry in
                        NavigationLink {
                            ReadingHistoryDetail(entry: entry)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(entry.date, style: .time)
                                    .font(.caption).foregroundStyle(CoachTheme.muted)
                                Text(entry.sentence).font(.headline).lineLimit(3)
                                Text("\(entry.grade) · 读对 \(entry.correct)/\(entry.total) 词")
                                    .font(.subheadline).foregroundStyle(CoachTheme.muted)
                            }
                            .padding(.vertical, 6)
                        }
                        .listRowBackground(CoachTheme.surface)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(CoachTheme.canvas)
        .navigationTitle("跟读历史")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ReadingHistoryDetail: View {
    let entry: ReadingHistoryEntry

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                CoachCard {
                    Text(entry.date.formatted(date: .long, time: .shortened))
                        .font(.subheadline).foregroundStyle(CoachTheme.muted)
                    Text(entry.sentence).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                    if entry.reconstructed {
                        Text("旧记录仅保存了单词，以上按原顺序显示。").font(.footnote)
                    }
                    Text("\(entry.grade) · 读对 \(entry.correct)/\(entry.total) 词")
                        .font(.headline).foregroundStyle(CoachTheme.accent)
                }
                CoachCard {
                    Text(entry.differencesOnly ? "已保存的差异" : "逐词结果").font(.headline)
                    if entry.words.isEmpty {
                        Text("没有保存逐词信息。").foregroundStyle(CoachTheme.muted)
                    }
                    ForEach(Array(entry.words.enumerated()), id: \.offset) { index, word in
                        if index > 0 { Divider() }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(word.referenceWord).font(.body.bold())
                            status(word.status).font(.subheadline)
                            if let heard = word.heard, !heard.isEmpty, word.status == .substituted {
                                Text("识别为 \(heard)").font(.footnote).foregroundStyle(CoachTheme.muted)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding()
        }
        .background(CoachTheme.canvas)
        .navigationTitle("跟读详情")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func status(_ status: EvaluationWordStatus) -> some View {
        switch status {
        case .correct:
            Label("读对了", systemImage: "checkmark.circle").foregroundStyle(CoachTheme.positive)
        case .substituted:
            Label("读错了", systemImage: "xmark.circle").foregroundStyle(CoachTheme.attention)
        case .missing:
            Label("漏读", systemImage: "minus.circle").foregroundStyle(CoachTheme.attention)
        case .unclear:
            Label("没听清，本次未评", systemImage: "questionmark.circle").foregroundStyle(CoachTheme.muted)
        }
    }
}
