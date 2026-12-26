import Foundation

enum RecordFilter: String, CaseIterable {
    case all = "전체"
    case memos = "메모"
    case memories = "추억"
}

struct JournalEntry: Identifiable {
    enum Content {
        case memo(Memo)
        case memory(MemoryEvent)
        case meeting
    }

    enum ID: Hashable {
        case memo(UUID), memory(UUID), meeting(UUID)
    }

    let person: Person
    let content: Content
    let date: Date
    let id: ID

    var text: String {
        switch content {
        case .meeting: [person.metPlace, person.metContext].filter { !$0.isEmpty }.joined(separator: " · ")
        case .memory(let item): [item.title, item.place, item.details].filter { !$0.isEmpty }.joined(separator: " · ")
        case .memo(let item): item.text
        }
    }

    var label: String {
        switch content {
        case .meeting: "첫 만남"
        case .memory: "추억"
        case .memo(let item): item.isPinned ? "고정 메모" : "메모"
        }
    }

    private var writtenAt: Date {
        switch content {
        case .meeting: .distantPast
        case .memory(let event): event.createdAt
        case .memo(let memo): memo.createdAt
        }
    }

    static func feed(_ people: [Person], filter: RecordFilter = .all, query: String = "") -> [Self] {
        var result: [Self] = []
        for person in people {
            if filter != .memories {
                for memo in person.memos {
                    result.append(Self(person: person, content: .memo(memo), date: memo.createdAt, id: .memo(memo.id)))
                }
            }
            if filter != .memos {
                for event in person.memories {
                    result.append(Self(person: person, content: .memory(event), date: event.date, id: .memory(event.id)))
                }
                if let day = person.metDate {
                    result.append(Self(person: person, content: .meeting, date: day, id: .meeting(person.id)))
                }
            }
        }
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        if !words.isEmpty {
            result = result.filter { entry in
                let haystack = [entry.person.name, entry.label, entry.text].joined(separator: " ")
                return words.allSatisfy { haystack.localizedStandardContains($0) }
            }
        }
        let calendar = Calendar.current
        return result.sorted {
            let order = calendar.compare($0.date, to: $1.date, toGranularity: .day)
            if order != .orderedSame { return order == .orderedDescending }
            if $0.writtenAt != $1.writtenAt { return $0.writtenAt > $1.writtenAt }
            return $0.person.name.localizedStandardCompare($1.person.name) == .orderedAscending
        }
    }
}
