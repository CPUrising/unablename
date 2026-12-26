import SwiftUI

struct LatestExplanationLink: View {
    let latest: ExplanationVersion

    var body: some View {
        NavigationLink {
            SavedExplanationView(version: latest)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label("查看上次讲解", systemImage: "clock.arrow.circlepath")
                    .font(CoachTheme.action).foregroundStyle(CoachTheme.accent)
                Text("\(latest.completedAt.formatted(date: .numeric, time: .shortened)) · \(latest.mode)")
                    .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ExplanationHistoryLink: View {
    let versions: [ExplanationVersion]

    var body: some View {
        NavigationLink {
            List(versions) { version in
                NavigationLink {
                    SavedExplanationView(version: version)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(version.completedAt.formatted(date: .numeric, time: .standard))
                            .font(.headline)
                        Text(version.mode).foregroundStyle(CoachTheme.accent)
                        Text(version.question).lineLimit(2)
                        Text(version.text).font(.footnote).foregroundStyle(CoachTheme.muted).lineLimit(2)
                    }
                }
            }
            .navigationTitle("讲解记录")
            .navigationBarTitleDisplayMode(.inline)
        } label: {
            HStack {
                Text("查看全部讲解记录（\(versions.count)）")
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .foregroundStyle(CoachTheme.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SavedExplanationView: View {
    let version: ExplanationVersion
    @State private var speaker = ExplanationSpeaker()

    var body: some View {
        ScrollView {
            VStack(spacing: CoachTheme.Space.page) {
                CoachCard {
                    Text("\(version.completedAt.formatted(date: .long, time: .standard)) · \(version.mode)")
                        .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                    Text("当时的题目").font(CoachTheme.action)
                    Text(version.question).textSelection(.enabled)
                    CoachButton(title: speaker.isSpeaking ? "停止朗读" : "朗读讲解", emphasis: .secondary) {
                        if speaker.isSpeaking { speaker.stop() }
                        else { speaker.speak(version.text) }
                    }
                }
                ExplanationSections(text: version.text, streaming: false)
            }
            .padding(CoachTheme.Space.page)
        }
        .background(CoachTheme.canvas)
        .navigationTitle("已保存的讲解")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { speaker.stop() }
    }
}
