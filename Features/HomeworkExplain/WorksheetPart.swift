import Foundation

struct WorksheetPart: Identifiable {
    let id = UUID()
    var text: String
    var box = CGRect(x: 0, y: 0, width: 1, height: 1)
    var kind: HomeworkKind?
    var selected = true

    static func suggest(_ lines: [WorksheetLine], text: String, kind: HomeworkKind?) -> [Self] {
        let whole = [Self(text: text, kind: kind)]
        guard WorksheetLine.singleColumn(lines),
              OCRTextNormalizer.normalize(lines: lines.map(\.text)) == text else { return whole }
        let headings = lines.indices.filter {
            lines[$0].text.range(of: #"^\s*(?:[一二三四五六七八九十]+[、.．，]|[IVX]+[.、]|(?:Part|Section)\s+[A-Z0-9]+\b)"#,
                                 options: .regularExpression) != nil
        }
        var starts = headings
        if headings.isEmpty {
            starts = []
            var grouped = false
            for (i, line) in lines.enumerated() {
                let numbered = line.text.range(of: #"^\s*(?:[（(]\d{1,2}[）)]|\d{1,2}[.．、)）](?!\d))"#,
                                                options: .regularExpression) != nil
                if numbered && !grouped { starts.append(i) }
                if line.text.range(of: #"阅读|选词|词框|词盒|共用|完形|read (?:the|and)|passage|word (?:bank|box)|words (?:in|from)|cloze"#,
                                   options: [.regularExpression, .caseInsensitive]) != nil {
                    grouped = true
                }
            }
        }
        guard starts.count > 1 else { return whole }
        starts[0] = 0
        let edges: [CGFloat] = [0] + starts.dropFirst().map {
            (lines[$0 - 1].rect.maxY + lines[$0].rect.minY) / 2
        } + [1]
        starts.append(lines.count)
        return (0..<starts.count - 1).map { i in
            let body = OCRTextNormalizer.normalize(lines: lines[starts[i]..<starts[i + 1]].map(\.text))
            return Self(text: body, box: CGRect(x: 0, y: edges[i], width: 1, height: edges[i+1] - edges[i]), kind: kind)
        }
    }
}

extension Array where Element == WorksheetPart {
    mutating func dividePart(_ i: Int) {
        let part = self[i]
        let rows = part.text.components(separatedBy: "\n")
        let pivot = (rows.count + 1) / 2
        let halves = part.box.divided(atDistance: part.box.height / 2, from: .minYEdge)
        self[i].text = rows.prefix(pivot).joined(separator: "\n")
        self[i].box = halves.slice
        insert(WorksheetPart(text: rows.dropFirst(pivot).joined(separator: "\n"), box: halves.remainder,
                             kind: part.kind, selected: part.selected), at: i + 1)
    }

    mutating func mergePart(_ i: Int) {
        let next = remove(at: i + 1)
        self[i].box = self[i].box.union(next.box)
        self[i].text = [self[i].text, next.text].filter { !$0.isEmpty }.joined(separator: "\n")
        self[i].selected = self[i].selected || next.selected
    }
}
