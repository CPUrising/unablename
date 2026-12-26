import Foundation

struct HomeworkTimeline {
    enum Group: Hashable {
        case year(Int)
        case month(Int, Int)
        case day(Date)
        case unpracticed

        var collapsible: Bool {
            switch self {
            case .year, .month: true
            case .day, .unpracticed: false
            }
        }
    }

    struct Section: Identifiable {
        let id: Group
        let title: String
        let entries: [HomeworkEntry]
        let depth: Int
    }

    let counts: [HomeworkKind: Int]
    let sections: [Section]

    init(entries: [HomeworkEntry], filter: HomeworkKind?, expanded: Set<Group>,
         now: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        let thisYear = calendar.component(.year, from: today)
        let thisMonth = calendar.component(.month, from: today)
        let byKind = Dictionary(grouping: entries, by: \.kind)
        counts = byKind.mapValues(\.count)
        let visible = filter.map { byKind[$0] ?? [] } ?? entries
        let submitted = visible.filter { $0.sampleID == nil }.sorted {
            if $0.submitted == $1.submitted { return $0.id.uuidString < $1.id.uuidString }
            return $0.submitted > $1.submitted
        }
        var output: [Section] = []
        let years = Dictionary(grouping: submitted) { calendar.component(.year, from: $0.submitted) }
        for year in years.keys.sorted(by: >) {
            let annual = years[year] ?? []
            if year != thisYear {
                let group = Group.year(year)
                output.append(Section(id: group, title: "\(year)年", entries: annual, depth: 0))
                guard expanded.contains(group) else { continue }
            }
            let months = Dictionary(grouping: annual) { calendar.component(.month, from: $0.submitted) }
            for month in months.keys.sorted(by: >) {
                let monthly = months[month] ?? []
                let current = year == thisYear && month == thisMonth
                if !current {
                    let group = Group.month(year, month)
                    output.append(Section(id: group, title: "\(month)月", entries: monthly, depth: year == thisYear ? 0 : 1))
                    guard expanded.contains(group) else { continue }
                }
                let days = Dictionary(grouping: monthly) { calendar.startOfDay(for: $0.submitted) }
                for day in days.keys.sorted(by: >) {
                    var title = "\(month)月\(calendar.component(.day, from: day))日"
                    if day == today { title = "今天" }
                    if current && day == yesterday { title = "昨天" }
                    output.append(Section(id: .day(day), title: title, entries: days[day] ?? [],
                                          depth: current ? 0 : (year == thisYear ? 1 : 2)))
                }
            }
        }
        let pending = visible.filter { $0.sampleID != nil }
        if !pending.isEmpty {
            output.append(Section(id: .unpracticed, title: "未练习", entries: pending, depth: 0))
        }
        sections = output
    }
}
