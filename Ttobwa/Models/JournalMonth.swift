import Foundation

/// 기록은 작성한 날(메모) 또는 실제로 만난 날(추억·첫 만남)에, 생일은 매년 돌아오는 날에 표시한다.
struct JournalMonth {
    enum Marker: String, CaseIterable {
        case memory = "추억"
        case meeting = "첫 만남"
        case memo = "메모"
        case birthday = "생일"
        case followUp = "챙길 일"
    }

    struct Birthday: Identifiable {
        let person: Person
        let observedEarly: Bool

        var id: UUID { person.id }
    }

    struct Day: Identifiable {
        let date: Date
        let number: Int
        let entries: [JournalEntry]
        let birthdays: [Birthday]
        let plans: [FollowUp]
        var id: Date { date }

        var counts: [Marker: Int] {
            var result: [Marker: Int] = [:]
            for entry in entries {
                switch entry.content {
                case .memory: result[.memory, default: 0] += 1
                case .meeting: result[.meeting, default: 0] += 1
                case .memo: result[.memo, default: 0] += 1
                }
            }
            if !plans.isEmpty { result[.followUp] = plans.count }
            if !birthdays.isEmpty { result[.birthday] = birthdays.count }
            return result
        }
    }

    let days: [Day]
    let leadingSpaces: Int
    let calendar: Calendar
    let totals: [Marker: Int]

    init(
        people: [Person], containing date: Date, filter: RecordFilter = .all,
        query: String = "", timeZone: TimeZone = .current
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
        guard let month = calendar.dateInterval(of: .month, for: date),
              let numbers = calendar.range(of: .day, in: .month, for: date) else {
            days = []
            leadingSpaces = 0
            totals = [:]
            return
        }

        // 일요일이 첫 열이다. 기간의 끝인 다음 달 1일 자정은 포함하지 않는다.
        leadingSpaces = calendar.component(.weekday, from: month.start) - 1
        let entries = JournalEntry.feed(people, filter: filter, query: query,
                                        within: month.start..<month.end, calendar: calendar)
        let grouped = Dictionary(grouping: entries) { calendar.component(.day, from: $0.date) }

        var plans: [Int: [FollowUp]] = [:]
        if filter == .all {
            let search = RecordSearch(query)
            for person in people {
                for item in person.followUps where (month.start..<month.end).contains(item.dueAt) {
                    if query.trimmed.isEmpty || search.containsAllWords(in: person.name + " " + item.title) {
                        plans[calendar.component(.day, from: item.dueAt), default: []].append(item)
                    }
                }
            }
        }

        var birthdays: [Int: [Birthday]] = [:]
        if filter == .all, query.trimmed.isEmpty {
            let monthNumber = calendar.component(.month, from: date)
            for person in people {
                guard let birthday = person.birthday,
                      calendar.component(.month, from: birthday) == monthNumber else { continue }
                let day = calendar.component(.day, from: birthday)
                // 다가오는 생일과 동일하게 평년 2월 29일생은 28일에 안내한다.
                let observed = min(day, numbers.count)
                birthdays[observed, default: []].append(Birthday(person: person, observedEarly: observed != day))
            }
        }
        days = numbers.compactMap { number in
            var parts = calendar.dateComponents([.year, .month], from: month.start)
            parts.day = number
            parts.hour = 12
            guard let day = calendar.date(from: parts), calendar.component(.day, from: day) == number else { return nil }
            let sorted = (birthdays[number] ?? []).sorted { first, second in
                if first.observedEarly != second.observedEarly { return !first.observedEarly }
                return first.person.name.localizedStandardCompare(second.person.name) == .orderedAscending
            }
            return Day(date: day, number: number, entries: grouped[number] ?? [], birthdays: sorted,
                       plans: (plans[number] ?? []).sorted { $0.dueAt < $1.dueAt })
        }
        totals = days.reduce(into: [:]) { result, day in
            result.merge(day.counts, uniquingKeysWith: +)
        }
    }
}
