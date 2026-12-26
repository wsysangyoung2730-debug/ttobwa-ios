import XCTest
import SwiftData
@testable import Ttobwa

final class JournalTests: XCTestCase {
    @MainActor
    func testFirstMeetingFollowsProfileAndBackdatedMemoryUsesEventDay() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "단비")
        context.insert(person)
        let before = Date(timeIntervalSince1970: 1_600_000_000)
        person.metDate = before
        person.metPlace = "전주"
        let memory = MemoryEvent(title: "전시 관람", date: before.addingTimeInterval(86400), person: person)
        memory.createdAt = .distantFuture
        context.insert(memory)
        let note = Memo(text: "말차 라떼", person: person)
        context.insert(note)
        try context.commitChanges()
        let entries = JournalEntry.feed([person])
        XCTAssertEqual(entries.map(\.id), [.memo(note.id), .memory(memory.id), .meeting(person.id)])
        XCTAssertEqual(JournalEntry.feed([person], filter: .memories, query: "단비 전주").count, 1)
        XCTAssertEqual(JournalEntry.feed([person], filter: .memos, query: "전주").count, 0)
        XCTAssertEqual(JournalEntry.feed([person], query: "라떼 말차").count, 1)
        person.metDate = nil
        XCTAssertEqual(JournalEntry.feed([person], filter: .memories).count, 1)
    }
}
