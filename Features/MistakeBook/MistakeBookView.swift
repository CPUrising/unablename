import Charts
import SwiftUI

struct MistakeBookView: View {
    private static let maxChartWords = 8

    @Environment(MistakeBookStore.self) private var store
    @State private var infoMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let warning = store.storageWarning {
                        banner(warning, systemImage: "exclamationmark.triangle.fill", color: .orange)
                    }
                    if let errorMessage {
                        banner(errorMessage, systemImage: "exclamationmark.triangle.fill", color: .orange)
                    }
                    if let infoMessage {
                        banner(infoMessage, systemImage: "info.circle", color: .blue)
                    }

                    if store.records.isEmpty {
                        emptyState
                    } else {
                        dueReviewSection
                        reportSection
                        recordsSection
                    }
                }
                .padding()
            }
            .navigationTitle("错题本")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("还没有错题记录", systemImage: "book")
                .font(.headline)
            Text("在「口语跟读」的评测结果或「拍照讲题」的讲解结果里点「加入错题本」，就能在这里看到薄弱词、学习报告和今日待复习。")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button {
                loadSamples()
            } label: {
                Label("载入示例数据", systemImage: "tray.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    private var dueReviewSection: some View {
        let dueItems = store.dueReviewItems()
        return VStack(alignment: .leading, spacing: 10) {
            Text("今日待复习")
                .font(.headline)
            if dueItems.isEmpty {
                Text("今天没有到期的复习。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(dueItems) { item in
                    dueReviewRow(item)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    private func dueReviewRow(_ item: ReviewItem) -> some View {
        let count = store.weakWords.first { $0.word.lowercased() == item.wordKey }?.count ?? 0
        let sentences = store.targetSentences(for: item.displayWord)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(item.displayWord)
                    .font(.body.weight(.semibold))
                if count > 0 {
                    Text("出现 \(count) 次")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("已复习") {
                    perform { try store.markReviewed(item) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button("已掌握") {
                    perform { try store.markMastered(item) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            if !sentences.isEmpty {
                Text("所属目标句：\(sentences.joined(separator: " / "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    private var reportSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("学习报告")
                .font(.headline)
            weakWordsBlock
            observationsBlock
            trendBlock
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var weakWordsBlock: some View {
        let weakWords = store.weakWords
        VStack(alignment: .leading, spacing: 8) {
            Text("薄弱词分布")
                .font(.subheadline)
            if weakWords.isEmpty {
                Text("暂无薄弱词")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Chart(Array(weakWords.prefix(Self.maxChartWords))) { stat in
                    BarMark(
                        x: .value("次数", stat.count),
                        y: .value("词", stat.word)
                    )
                    .foregroundStyle(Color.orange.gradient)
                }
                .chartXAxis {
                    AxisMarks(position: .bottom, values: .automatic(desiredCount: 4))
                }
                .frame(height: CGFloat(min(weakWords.count, Self.maxChartWords)) * 30 + 40)
                if weakWords.count > Self.maxChartWords {
                    Text("仅展示出现次数最多的 \(Self.maxChartWords) 个词")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var observationsBlock: some View {
        let observations = store.observations
        if !observations.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("待观察（没听清，本次未评，不计入薄弱点）")
                    .font(.subheadline)
                ForEach(observations) { stat in
                    Text("? \(stat.word) · 出现 \(stat.count) 次")
                        .font(.footnote)
                        .foregroundStyle(.purple)
                }
            }
        }
    }

    @ViewBuilder
    private var trendBlock: some View {
        let points = store.trendPoints
        VStack(alignment: .leading, spacing: 8) {
            Text("口语进步趋势")
                .font(.subheadline)
            if points.count >= 2 {
                Chart(points) { point in
                    LineMark(
                        x: .value("日期", point.date),
                        y: .value("内部连续分", point.totalScore)
                    )
                    .interpolationMethod(.catmullRom)
                    PointMark(
                        x: .value("日期", point.date),
                        y: .value("内部连续分", point.totalScore)
                    )
                }
                .chartYScale(domain: 0...100)
                .frame(height: 160)
                Text("内部连续分仅用于观察练习变化，不代表考试分数。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("口语练习记录不足两条，暂时画不出趋势。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("全部记录（\(store.records.count)）")
                .font(.headline)
            ForEach(store.records) { record in
                NavigationLink {
                    MistakeRecordDetailView(record: record)
                } label: {
                    recordRow(record)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func recordRow(_ record: MistakeRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(kindTitle(record.kind), systemImage: kindIcon(record.kind))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(record.kind == .speaking ? Color.accentColor : Color.green)
                Spacer()
                Text(record.createdAt.formatted(date: .numeric, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(summary(for: record))
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func summary(for record: MistakeRecord) -> String {
        switch record.kind {
        case .speaking:
            let grade = record.gradeTitle.isEmpty ? "本次未评分" : record.gradeTitle
            var text = "\(grade) · 已确认 \(record.confirmedWordCount)/\(record.referenceWordCount) 词"
            let unclearCount = record.wordDiffs.filter { $0.outcome == .unclear }.count
            if unclearCount > 0 {
                text += " · \(unclearCount) 词未评"
            }
            return "\(record.targetSentence)\n\(text)"
        case .homework:
            return record.questionText
        }
    }

    private func kindTitle(_ kind: MistakeRecordKind) -> String {
        switch kind {
        case .speaking:
            "口语跟读"
        case .homework:
            "拍照讲题"
        }
    }

    private func kindIcon(_ kind: MistakeRecordKind) -> String {
        switch kind {
        case .speaking:
            "waveform"
        case .homework:
            "camera.viewfinder"
        }
    }

    private func loadSamples() {
        do {
            let loaded = try store.loadSamplesIfNeeded()
            infoMessage = loaded ? "已载入示例数据" : "示例数据已存在"
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "示例数据加载失败，请稍后重试。"
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "操作失败，请重试。"
        }
    }

    private func banner(_ message: String, systemImage: String, color: Color) -> some View {
        Label(message, systemImage: systemImage)
            .font(.footnote)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }
}
