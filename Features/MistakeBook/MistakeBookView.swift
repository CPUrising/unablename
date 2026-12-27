import Charts
import SwiftUI

struct MistakeBookView: View {
    private static let maxChartWords = 8

    @Environment(HomeworkLibrary.self) private var library
    @Environment(LearningFolderStore.self) private var folders
    @Environment(MistakeBookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var history: LearningHistory? = nil
    var infoMessage: String? = nil
    @State private var errorMessage: String?

    @ScaledMetric(relativeTo: .caption) private var wordRowHeight: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var trendHeight: CGFloat = 160
    @State private var sourceScope = MistakeScope.all
    @State private var choosingSource = false
    @State private var period = WeakWordPeriod.week
    @State private var reportDate = Date()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingReport = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("错题本栏目", selection: $showingReport) {
                    Text("错题记录").tag(false)
                    Text("学习报告").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if let warning = store.storageWarning {
                            banner(warning, systemImage: "exclamationmark.triangle.fill", color: CoachTheme.attention)
                        }
                        if let errorMessage {
                            banner(errorMessage, systemImage: "exclamationmark.triangle.fill", color: CoachTheme.attention)
                        }
                        if let infoMessage {
                            banner(infoMessage, systemImage: "info.circle", color: CoachTheme.accent)
                        }
                        if showingReport {
                            reportSection
                        } else if store.records.isEmpty {
                            emptyState
                        } else {
                            dueReviewSection
                            recordsSection
                        }
                    }
                    .padding()
                }
                .id(showingReport)
            }
            .background(CoachTheme.canvas)
            .tint(CoachTheme.accent)
            .navigationTitle(store.isDemo ? "演示错题本" : "错题本")
            .toolbar {
                if store.isDemo {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("退出演示") { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $choosingSource) {
                MistakeSourcePicker(scope: $sourceScope)
            }
            .onChange(of: folders.tree.folders) { _, items in
                if case .folder(let id) = sourceScope, items[id] == nil { sourceScope = .all }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }


    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("还没有错题记录", systemImage: "book").font(.headline)
            if store.isDemo {
                Text("可以退出演示后重新载入。")
            } else {
                Text("在跟读结果或讲题页面点「加入错题本」，就能在这里复习。")
                    .foregroundStyle(CoachTheme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var dueReviewSection: some View {
        let dueItems = store.dueReviewItems()
        return VStack(alignment: .leading, spacing: 10) {
            Label("今日待复习 · \(dueItems.count) 个词", systemImage: "calendar")
                .foregroundStyle(CoachTheme.positive)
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
        .background(CoachTheme.mint, in: RoundedRectangle(cornerRadius: 12))
    }

    private func dueReviewRow(_ item: ReviewItem) -> some View {
        let count = store.weakWords.first { $0.word.lowercased() == item.wordKey }?.count ?? 0
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(store.targetSentences(for: item.displayWord), id: \.self) { sentence in
                    Text(sentence).fixedSize(horizontal: false, vertical: true)
                }
                layout {
                    Button { perform { try store.markReviewed(item) } } label: {
                        Text("已复习").frame(minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("标记 \(item.displayWord) 已复习")
                    Button { perform { try store.markMastered(item) } } label: {
                        Text("已掌握").frame(minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("标记 \(item.displayWord) 已掌握")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            Text("\(item.displayWord) · 出现 \(count) 次")
                .font(.headline)
                .foregroundStyle(CoachTheme.ink)
        }
        .padding(12)
        .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private var reportSection: some View {
        let dates = period.dates(through: reportDate)
        let report = history?.report(wordDates: dates) ?? SavedLearningSummary(records: store.records, wordDates: dates)
        return Group {
            CoachCard {
                if let warning = history?.warning ?? history?.samples.storageWarning {
                    Text(warning).foregroundStyle(CoachTheme.attention)
                }
                Label("学习记录", systemImage: "bookmark.fill").font(.headline)
                Text("讲题 \(report.homeworkCount) 次 · 跟读 \(report.speakingCount) 次")
                    .font(.title3.bold())
                Text(store.isDemo ? "这里只展示演示数据。" : "完成讲题或跟读评测后自动更新，无需加入错题本。")
                    .font(.footnote).foregroundStyle(CoachTheme.muted)
                if !store.isDemo {
                    Text("包含自定义句保留的历史，每句最近 50 次。内置句和讲题从本次升级开始统计。")
                        .font(.footnote).foregroundStyle(CoachTheme.muted)
                }
                if report.speakingCount == 0 {
                    Text("还没有完成跟读评测。")
                }
            }
            if report.speakingCount > 0 {
                CoachCard {
                    Text("统计时段").font(.headline)
                    Picker("统计时段", selection: $period) {
                        ForEach(WeakWordPeriod.allCases, id: \.self) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("\(dates.lowerBound.formatted(.dateTime.month(.defaultDigits).day())) – \(reportDate.formatted(.dateTime.month(.defaultDigits).day())) · 跟读 \(report.periodCount) 次")
                        .font(.footnote).foregroundStyle(CoachTheme.muted)
                }
                CoachCard {
                    Text("薄弱词分布").font(.headline)
                    if report.periodCount == 0 {
                        Text("该时段暂无跟读记录。").foregroundStyle(CoachTheme.muted)
                    } else {
                        weakWordsBlock(report.weakWords)
                        observationsBlock(report.observations)
                    }
                    if let suggestion = report.suggestion {
                        Divider()
                        Label("陪练建议", systemImage: "bubble.left.and.bubble.right")
                            .font(.headline).foregroundStyle(CoachTheme.accent)
                        Text(suggestion)
                    }
                }
                CoachCard {
                    trendBlock(DailyReading.group(report.points, within: dates))
                    Divider()
                    NavigationLink {
                        ReadingHistoryView(entries: report.entries)
                    } label: {
                        HStack {
                            Text("查看全部跟读记录").font(.headline)
                            Spacer()
                            Text("\(report.speakingCount) 次")
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                        .foregroundStyle(CoachTheme.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onAppear { reportDate = .now }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reportDate = .now }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            reportDate = .now
        }
    }

    private func weakWordsBlock(_ weakWords: [WeakWordStat]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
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
                    .foregroundStyle(CoachTheme.attention.gradient)
                }
                .chartXAxis {
                    AxisMarks(position: .bottom, values: .automatic(desiredCount: 4))
                }
                .frame(height: CGFloat(min(weakWords.count, Self.maxChartWords)) * wordRowHeight + 40)
                Text("读错或漏读的出现次数，同一句中重复出现会分别计数。")
                    .font(.footnote).foregroundStyle(CoachTheme.muted)
                Text(weakWords.prefix(Self.maxChartWords).map { "\($0.word) \($0.count) 次" }.joined(separator: " · "))
                    .font(.footnote)
                if weakWords.count > Self.maxChartWords {
                    Text("仅展示出现次数最多的 \(Self.maxChartWords) 个词")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func observationsBlock(_ observations: [WeakWordStat]) -> some View {
        if !observations.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("待观察（没听清，本次未评，不计入薄弱点）")
                    .font(.subheadline)
                ForEach(observations) { stat in
                    Text("? \(stat.word) · 出现 \(stat.count) 次")
                        .font(.footnote)
                        .foregroundStyle(CoachTheme.muted)
                }
            }
        }
    }

    private func trendBlock(_ days: [DailyReading]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("每日读对词数占比").font(.subheadline)
            if let first = days.first, let last = days.last {
                if days.count == 1 {
                    Text("\(first.date.formatted(date: .abbreviated, time: .omitted)) · \(first.correctShare.formatted(.percent.precision(.fractionLength(0))))（\(first.correct)/\(first.total) 词）")
                        .font(.headline)
                } else {
                    DailyReadingChart(days: days, first: first.date, last: last.date)
                        .frame(height: trendHeight)
                }
                Text("当天读对词数之和 ÷ 当天原句总词数之和。没听清的词计入总词数，不算读错。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("所选时段内没有已评分的跟读记录。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var recordsSection: some View {
        let sources = MistakeSources(folders: folders, library: library, history: history)
        let rows = sources.rows(store.records, scope: sourceScope)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近记录（\(rows.count)）").font(.headline)
                Spacer()
                if !store.isDemo {
                    Button {
                        choosingSource = true
                    } label: {
                        Label(sourceScope.title(in: folders.tree), systemImage: "line.3.horizontal.decrease.circle")
                            .multilineTextAlignment(.trailing).frame(minHeight: 44)
                    }
                }
            }
            if rows.isEmpty {
                Text("这个范围内暂无错题。").foregroundStyle(.secondary)
                Button("查看全部记录") { sourceScope = .all }
            }
            ForEach(rows) { row in
                NavigationLink {
                    MistakeRecordDetailView(record: row.record, history: history)
                } label: {
                    recordRow(row.record, source: row.source)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func recordRow(_ record: MistakeRecord, source: MistakeSource) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(kindTitle(record.kind), systemImage: kindIcon(record.kind))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(record.kind == .speaking ? Color.accentColor : Color.green)
                Spacer()
                Text(record.createdAt.formatted(date: .numeric, time: .shortened))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if !store.isDemo { MistakeSourceLabel(record: record, source: source, compact: true) }
            Text(summary(for: record))
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: 10))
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

private struct DailyReadingChart: View {
    let days: [DailyReading]
    let first: Date
    let last: Date
    @ScaledMetric(relativeTo: .caption) private var shortWidth: CGFloat = 52

    var body: some View {
        let acrossYears = !Calendar.current.isDate(first, equalTo: last, toGranularity: .year)
        let width = acrossYears ? shortWidth * 1.8 : shortWidth
        GeometryReader { proxy in
            let ticks = dates(limit: max(2, Int((proxy.size.width - 48) / width)))
            Chart(days) { day in
                LineMark(x: .value("日期", day.date), y: .value("读对占比", day.correctShare))
                PointMark(x: .value("日期", day.date), y: .value("读对占比", day.correctShare))
            }
            .chartXScale(range: .plotDimension(startPadding: width / 2, endPadding: width / 2))
            .chartXAxis {
                AxisMarks(values: ticks) { value in
                    AxisGridLine()
                    AxisValueLabel(anchor: .top) {
                        if let date = value.as(Date.self) {
                            Text(date, format: acrossYears
                                 ? .dateTime.year().month(.defaultDigits).day().locale(Locale(identifier: "zh_CN"))
                                 : .dateTime.month(.defaultDigits).day().locale(Locale(identifier: "zh_CN")))
                                .font(.caption).fixedSize()
                        }
                    }
                }
            }
            .chartYScale(domain: 0.0...1.0)
            .chartYAxis {
                AxisMarks(values: [0.0, 0.25, 0.5, 0.75, 1.0]) {
                    AxisGridLine()
                    AxisValueLabel(format: FloatingPointFormatStyle<Double>.Percent.percent)
                }
            }
        }
    }

    // 保留首尾日期，按实际时间间隔筛选中间标签，不删减数据点。
    private func dates(limit: Int) -> [Date] {
        let gap = last.timeIntervalSince(first) / Double(limit - 1)
        var result = [first]
        var previous = first
        for day in days.dropFirst().dropLast() where day.date.timeIntervalSince(previous) >= gap
            && last.timeIntervalSince(day.date) >= gap {
            result.append(day.date)
            previous = day.date
        }
        return result + [last]
    }
}
