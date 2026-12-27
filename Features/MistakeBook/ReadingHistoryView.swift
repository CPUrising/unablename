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
                    if entry.reconstructed {
                        Text("旧记录仅保存了单词，下方按原顺序显示。").font(.footnote)
                    }
                    Text("\(entry.grade) · 读对 \(entry.correct)/\(entry.total) 词")
                        .font(.headline).foregroundStyle(CoachTheme.accent)
                }
                CoachCard {
                    Text("逐词反馈").font(.headline)
                    WordFeedbackSentence(sentence: entry.sentence, words: entry.words,
                                         differencesOnly: entry.differencesOnly)
                }
            }
            .padding()
        }
        .background(CoachTheme.canvas)
        .navigationTitle("跟读详情")
        .navigationBarTitleDisplayMode(.inline)
    }
}
