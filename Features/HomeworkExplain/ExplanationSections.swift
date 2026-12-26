import SwiftUI

struct ExplanationSection: Identifiable {
    let title: String
    let content: String
    var id: String { title }

    /// 只接受约定顺序的完整五段，避免将选项或正文误作答案。
    static func parse(_ raw: String) -> [Self]? {
        let titles = HomeworkPrompt.sectionTitles
        var sections: [[String]] = []
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let index = titles.firstIndex(of: trimmed) {
                guard index == sections.count else { return nil }
                sections.append([])
            } else if !sections.isEmpty {
                sections[sections.count - 1].append(line)
            } else if !trimmed.isEmpty {
                return nil
            }
        }
        guard sections.count == titles.count else { return nil }
        let parts = zip(titles, sections).map { title, lines in
            Self(title: title, content: lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return parts.allSatisfy { !$0.content.isEmpty } ? parts : nil
    }
}

struct ExplanationSections: View {
    let text: String
    let streaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: CoachTheme.Space.medium) {
            if !streaming, let sections = ExplanationSection.parse(text) {
                ForEach(sections) { section in
                    if section.title == "参考答案" {
                        VStack(alignment: .leading, spacing: CoachTheme.Space.small) {
                            Label(section.title, systemImage: "checkmark.seal.fill").font(CoachTheme.action)
                            Text(section.content).font(CoachTheme.sectionTitle)
                        }
                        .foregroundStyle(CoachTheme.positive)
                        .padding(CoachTheme.Space.page)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CoachTheme.mint, in: RoundedRectangle(cornerRadius: CoachTheme.cardRadius))
                    } else {
                        CoachCard {
                            Text(section.title).font(CoachTheme.action).foregroundStyle(CoachTheme.accent)
                            Text(section.content).lineSpacing(5)
                        }
                    }
                }
            } else {
                CoachCard {
                    Text("分步讲解").font(CoachTheme.sectionTitle)
                    Text(text).lineSpacing(5)
                }
            }
        }
        .textSelection(.enabled)
    }
}
