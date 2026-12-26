import Foundation

struct MeetingBrief {
    let pinned: [Memo]
    let latest: MemoryEvent?

    var isEmpty: Bool { pinned.isEmpty && latest == nil }

    init(person: Person, today: Date = .now, calendar: Calendar = .current) {
        let notes = person.memos.filter(\.isPinned).sorted { left, right in
            if left.updatedAt != right.updatedAt { return left.updatedAt > right.updatedAt }
            if left.createdAt != right.createdAt { return left.createdAt > right.createdAt }
            return left.id.uuidString < right.id.uuidString
        }
        pinned = Array(notes.prefix(2))

        // 추억은 날짜만 입력하므로 오늘 정오에 저장된 기록도 아침부터 보여 준다.
        latest = person.memories.lazy.filter {
            calendar.compare($0.date, to: today, toGranularity: .day) != .orderedDescending
        }.max { left, right in
            let order = calendar.compare(left.date, to: right.date, toGranularity: .day)
            if order != .orderedSame { return order == .orderedAscending }
            if left.createdAt != right.createdAt { return left.createdAt < right.createdAt }
            return left.id.uuidString > right.id.uuidString
        }
    }
}
