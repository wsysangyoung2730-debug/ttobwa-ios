import Foundation

struct TimelineYear: Identifiable {
    let year: Int
    let entries: [Entry]

    var id: Int { year }

    // 첫 만남은 프로필을 그대로 참조해 추억을 중복 저장하지 않는다.
    enum Entry: Identifiable {
        case firstMeeting(Person, Date)
        case memory(MemoryEvent)

        enum ID: Hashable {
            case firstMeeting(UUID)
            case memory(UUID)
        }

        var id: ID {
            switch self {
            case let .firstMeeting(person, _): .firstMeeting(person.id)
            case let .memory(event): .memory(event.id)
            }
        }

        var date: Date {
            switch self {
            case let .firstMeeting(_, date): date
            case let .memory(event): event.date
            }
        }

        var title: String {
            switch self {
            case let .firstMeeting(person, _):
                let place = person.metPlace.trimmed
                guard !place.isEmpty else { return "첫 만남" }
                return place.hasSuffix("에서") ? "\(place) 첫 만남" : "\(place)에서 첫 만남"
            case let .memory(event):
                return event.title
            }
        }

        var summary: String {
            switch self {
            case let .firstMeeting(person, _): person.metContext
            case let .memory(event): event.details.isEmpty ? event.place : event.details
            }
        }

        func comesBefore(_ other: Entry, calendar: Calendar) -> Bool {
            let order = calendar.compare(date, to: other.date, toGranularity: .day)
            guard order == .orderedSame else { return order == .orderedDescending }
            // 같은 날에는 최근 작성한 기록부터, 첫 만남은 마지막에 표시한다.
            switch (self, other) {
            case let (.memory(left), .memory(right)):
                if left.createdAt == right.createdAt {
                    return left.id.uuidString < right.id.uuidString
                }
                return left.createdAt > right.createdAt
            case (.memory, .firstMeeting): return true
            default: return false
            }
        }
    }

    static func grouped(for person: Person, timeZone: TimeZone = .current) -> [TimelineYear] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var entries = person.memories.map(Entry.memory)
        if let date = person.metDate {
            entries.append(.firstMeeting(person, date))
        }
        let years = Dictionary(grouping: entries) { calendar.component(.year, from: $0.date) }
        return years.map { year, items in
            TimelineYear(year: year, entries: items.sorted { $0.comesBefore($1, calendar: calendar) })
        }.sorted { $0.year > $1.year }
    }
}
