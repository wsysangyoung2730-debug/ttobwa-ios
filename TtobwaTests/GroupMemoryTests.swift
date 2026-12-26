import SwiftData
import XCTest
@testable import Ttobwa

final class GroupMemoryTests: XCTestCase {
    func testEachParticipantGetsOneIndependentCopyEvenWithMatchingNames() throws {
        let context = ModelContext(try Storage.makeContainer(inMemory: true))
        let host = Person(name: "서윤")
        let friend = Person(name: "서윤")
        let guest = Person(name: "수현")
        let other = Person(name: "지우")
        for person in [host, friend, guest, other] { context.insert(person) }
        try context.save()

        let day = Date(timeIntervalSince1970: 1_700_000_000)
        var draft = MemoryDraft(person: host, source: .memory(nil), initialDate: day)
        draft.title = "  소풍 "
        draft.place = " 한강 "
        draft.details = " 함께한 날 "
        draft.photo = Data([1, 2, 3])
        draft.additionalPersonIDs = [host.id, friend.id, guest.id, friend.id]
        try draft.save(for: host, in: context)

        let copies = try context.fetch(FetchDescriptor<MemoryEvent>())
        XCTAssertEqual(copies.count, 3)
        XCTAssertEqual(Set(copies.map(\.id)).count, 3)
        XCTAssertEqual(Set(copies.compactMap { $0.person?.id }), [host.id, friend.id, guest.id])
        XCTAssertTrue(other.memories.isEmpty)
        for copy in copies {
            XCTAssertEqual(copy.title, "소풍")
            XCTAssertEqual(copy.place, "한강")
            XCTAssertEqual(copy.details, "함께한 날")
            XCTAssertEqual(copy.photo, draft.photo)
            XCTAssertEqual(copy.person?.updatedAt, copy.updatedAt)
            XCTAssertTrue(Calendar.current.isDate(copy.date, inSameDayAs: day))
        }

        let original = try XCTUnwrap(host.memories.first)
        var edit = MemoryDraft(person: host, source: .memory(original))
        edit.title = "다른 제목"
        edit.photo = nil
        edit.additionalPersonIDs = [friend.id, other.id]
        try edit.save(for: host, in: context)
        XCTAssertEqual(original.title, "다른 제목")
        XCTAssertNil(original.photo)
        XCTAssertEqual(friend.memories.first?.title, "소풍")
        XCTAssertEqual(friend.memories.first?.photo, draft.photo)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MemoryEvent>()), 3)
        context.delete(host)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MemoryEvent>()), 2)
        XCTAssertEqual(guest.memories.first?.title, "소풍")
    }

    func testParticipantRemovedBeforeSaveLeavesAllTimelinesUntouched() throws {
        let context = ModelContext(try Storage.makeContainer(inMemory: true))
        let host = Person(name: "민하")
        let guest = Person(name: "이안")
        context.insert(host)
        context.insert(guest)
        try context.save()
        let original = MemoryDraft(person: host, source: .memory(nil))
        var draft = original
        draft.additionalPersonIDs = [guest.id, UUID()]
        XCTAssertNotEqual(draft, original)
        XCTAssertFalse(draft.canSave)
        draft.title = "번개 모임"
        XCTAssertThrowsError(try draft.save(for: host, in: context)) {
            XCTAssertEqual($0 as? MemoryDraft.SaveError, .missingParticipant)
        }
        XCTAssertTrue(host.memories.isEmpty)
        XCTAssertTrue(guest.memories.isEmpty)
        XCTAssertFalse(context.hasChanges)
    }

    func testSQLiteLoadsParticipantsByIDAndStoresThePhotoAfterReopening() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let schema = Schema([Person.self, Memo.self, MemoryEvent.self, FollowUp.self])
        let config = ModelConfiguration(schema: schema, url: folder.appendingPathComponent("group.store"),
                                        cloudKitDatabase: .none)
        let image = Data(repeating: 0xA5, count: 128 * 1024)
        do {
            let store = try ModelContainer(for: schema, configurations: config)
            let context = ModelContext(store)
            let first = Person(name: "해원")
            let second = Person(name: "다연")
            context.insert(first)
            context.insert(second)
            try context.save()

            var draft = MemoryDraft(person: first, source: .memory(nil))
            draft.title = "야유회"
            draft.photo = image
            draft.additionalPersonIDs = [second.id]
            try draft.save(for: first, in: context)
        }

        let store = try ModelContainer(for: schema, configurations: config)
        let read = ModelContext(store)
        let saved = try read.fetch(FetchDescriptor<MemoryEvent>())
        XCTAssertEqual(saved.count, 2)
        XCTAssertEqual(Set(saved.compactMap { $0.person?.name }), ["해원", "다연"])
        XCTAssertTrue(saved.allSatisfy { $0.photo == image })
    }

    func testFirstMeetingRemainsSpecificToOnePerson() throws {
        let context = ModelContext(try Storage.makeContainer(inMemory: true))
        let host = Person(name: "여름")
        let guest = Person(name: "가을")
        context.insert(host)
        context.insert(guest)
        var draft = MemoryDraft(person: host, source: .firstMeeting)
        draft.place = "도서관"
        draft.additionalPersonIDs = [guest.id]
        try draft.save(for: host, in: context)
        XCTAssertEqual(host.metPlace, "도서관")
        XCTAssertTrue(guest.metPlace.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MemoryEvent>()), 0)
    }
}
