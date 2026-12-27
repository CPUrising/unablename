import Foundation

struct SpeechTiming: Equatable, Sendable {
    let text: String
    let start: Double
    let end: Double

    static func aligned(_ times: [Self], words: [String], duration: Double) -> Bool {
        mapped(times, words: words, duration: duration) != nil
    }

    // 一个识别段可能含多个词。共用时间的词之间不能放切点。
    static func mapped(_ times: [Self], words: [String], duration: Double) -> [Self]? {
        guard !times.isEmpty, duration.isFinite else { return nil }
        var result: [Self] = []
        var previous = 0.0
        for time in times {
            let group = WordAligner.normalizeWords(time.text)
            guard time.start >= previous, time.end > time.start, time.end <= duration,
                  !group.isEmpty, words.dropFirst(result.count).starts(with: group) else { return nil }
            result.append(contentsOf: repeatElement(time, count: group.count))
            previous = time.end
        }
        return result.count == words.count ? result : nil
    }
}

struct SentenceClip: Identifiable, Equatable, Sendable {
    let id = UUID()
    var start: Double
    var end: Double
    var text: String
    var selected = true
    var needsPreview = true
    var duration: Double { end - start }
}

struct SentenceSplit: Sendable {
    let duration: Double
    var clips: [SentenceClip]

    static func pauses(levels: [Float], step: Double) -> [Double] {
        guard let peak = levels.max(), peak > 0 else { return [] }
        let threshold = min(0.025, peak * 0.08)
        var start: Int?
        var result: [Double] = []
        for (i, level) in levels.enumerated() {
            if level < threshold {
                if start == nil { start = i }
            } else if let first = start {
                if first > 0 && Double(i - first) * step >= 0.42 {
                    result.append(Double(i + first) * step / 2)
                }
                start = nil
            }
        }
        return result
    }

    static func suggest(text: String, duration: Double, pauses: [Double], timings: [SpeechTiming], levels: [Float] = []) -> Self {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let words = WordAligner.normalizeWords(text)
        if tokens.isEmpty {
            var start = 0.0
            var clips: [SentenceClip] = []
            for mark in pauses where mark - start >= 0.5 && duration - mark >= 0.5 {
                clips.append(SentenceClip(start: start, end: mark, text: ""))
                start = mark
            }
            clips.append(SentenceClip(start: start, end: duration, text: ""))
            return Self(duration: duration, clips: clips)
        }
        let mapped = SpeechTiming.mapped(timings, words: words, duration: duration)
        let aligned = mapped != nil
        var cuts: [Int: Double] = [:]
        var uncertain = Set<Int>()
        var count = 0
        var first = 0.0
        let lines = Set(text.split(whereSeparator: \.isNewline).dropLast().reduce(into: [Int]()) { result, line in
            result.append((result.last ?? 0) + line.split(whereSeparator: \.isWhitespace).count)
        })
        let abbreviations: Set<String> = ["mr.", "mrs.", "ms.", "dr.", "st.", "e.g.", "i.e.", "u.s.", "vs."]
        func endsSentence(_ token: String) -> Bool {
            let clean = token.trimmingCharacters(in: CharacterSet(charactersIn: "\"”’)]")).lowercased()
            return clean.last.map { ".!?。！？".contains($0) } == true && !abbreviations.contains(clean)
        }
        let hasTextCuts = !lines.isEmpty || tokens.dropLast().contains(where: endsSentence)
        for (i, token) in tokens.dropLast().enumerated() {
            count += WordAligner.normalizeWords(token).count
            guard count > 0, count < words.count else { continue }
            let terminal = endsSentence(token)
            if let mapped, mapped[count] == mapped[count - 1] { continue }
            let gap = mapped.map { $0[count].start - $0[count - 1].end } ?? 0
            let estimate = mapped.map { ($0[count].start + $0[count - 1].end) / 2 }
                ?? duration * Double(count) / Double(words.count)
            let near = pauses.filter { $0 > first + 0.3 && $0 < duration - 0.3 }
                .min { abs($0 - estimate) < abs($1 - estimate) }
            let pauseBoundary = !aligned && !hasTextCuts && abs((near ?? .infinity) - estimate) <= duration / Double(words.count) / 2
            guard terminal || lines.contains(i + 1) || gap >= 0.55 || pauseBoundary else { continue }
            var cut = estimate
            if let mapped {
                cut = refined(left: mapped[count - 1].end, right: mapped[count].start, levels: levels)
                if gap < 0.04 { uncertain.insert(i + 1) }
            }
            if !aligned, let near, abs(near - estimate) <= min(1.5, (estimate - first) * 0.4) { cut = near }
            guard cut - first >= 0.3, duration - cut >= 0.3 else { continue }
            cuts[i + 1] = cut
            first = cut
        }
        var clips: [SentenceClip] = []
        var start = 0.0
        var index = 0
        for stop in cuts.keys.sorted() + [tokens.count] {
            let end = cuts[stop] ?? duration
            clips.append(SentenceClip(start: start, end: end, text: tokens[index..<stop].joined(separator: " "),
                                      needsPreview: !aligned || uncertain.contains(index) || uncertain.contains(stop)))
            start = end
            index = stop
        }
        return Self(duration: duration, clips: clips)
    }
}

extension SentenceSplit {
    mutating func adjust(after i: Int, to time: Double) {
        guard clips.indices.contains(i), i + 1 < clips.count,
              time >= clips[i].start + 0.25, time <= clips[i + 1].end - 0.25 else { return }
        clips[i].end = time
        clips[i + 1].start = time
        clips[i].needsPreview = true
        clips[i + 1].needsPreview = true
    }

    mutating func divide(_ i: Int) {
        let old = clips[i]
        guard old.duration >= 0.5 else { return }
        let parts = old.text.split(whereSeparator: \.isWhitespace)
        let mid = (old.start + old.end) / 2
        let n = (parts.count + 1) / 2
        clips[i] = SentenceClip(start: old.start, end: mid, text: parts.prefix(n).joined(separator: " "), selected: old.selected)
        clips.insert(SentenceClip(start: mid, end: old.end, text: parts.dropFirst(n).joined(separator: " "),
                                  selected: old.selected), at: i + 1)
    }

    mutating func merge(_ i: Int) {
        guard i + 1 < clips.count else { return }
        let next = clips.remove(at: i + 1)
        clips[i].text = [clips[i].text, next.text].joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        clips[i].end = next.end
        clips[i].selected = clips[i].selected || next.selected
        clips[i].needsPreview = true
    }

    var issue: String? {
        guard clips.contains(where: \.selected) else { return "请至少选择一句。" }
        var previous = 0.0
        for (i, clip) in clips.enumerated() {
            let prefix = "第 \(i + 1) 句"
            guard clip.start == previous, clip.end <= duration, clip.duration >= 0.2499 else { return prefix + "时间范围无效。" }
            previous = clip.end
            guard clip.selected else { continue }
            if clip.duration > 60 { return prefix + "超过 60 秒，请继续拆分。" }
            if !clip.text.contains(where: { $0.isASCII && $0.isLetter }) { return prefix + "需要英文原句。" }
            if WordAligner.normalizeWords(clip.text).count > 30 { return prefix + "超过 30 词，请继续拆分。" }
            if clip.needsPreview { return prefix + "需要试听确认。" }
        }
        return previous == duration ? nil : "请检查最后一句的结束时间。"
    }
}

extension SentenceSplit {
    // 10 ms 能量窗，候选中心离词边界至少 15 ms，避免追逐静音底噪。
    static func refined(left: Double, right: Double, levels: [Float]) -> Double {
        let mid = (left + right) / 2
        guard right - left >= 0.04, left >= 0, right <= Double(levels.count) / 100 else { return mid }
        let center = Int(mid * 100)
        let baseline = levels[center]
        guard baseline.isFinite, baseline > 0.00032 else { return mid }
        var best = baseline
        var mark = mid
        for i in max(0, center - 12)...min(levels.count - 1, center + 12) {
            let time = (Double(i) + 0.5) / 100
            guard abs(time - mid) <= 0.12, time >= left + 0.015, time <= right - 0.015,
                  levels[i].isFinite, levels[i] >= 0 else { continue }
            if levels[i] < best || (levels[i] == best && abs(time - mid) < abs(mark - mid)) {
                best = levels[i]
                mark = time
            }
        }
        return best <= baseline * 0.89125 ? mark : mid
    }
}
