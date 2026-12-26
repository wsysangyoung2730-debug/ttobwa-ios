import Foundation
import SwiftData
import XCTest
@testable import Ttobwa

final class StorageTests: XCTestCase {
    @MainActor
    func testReclassifyingKeepsDetailsAndDeletingCascades() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "  하늘  ")
        person.relation = .closeFriend
        person.likes = "바닐라라떼"
        context.insert(person)
        context.insert(Memo(text: "도예 수업", person: person))
        context.insert(MemoryEvent(title: "부산 여행", date: .now, person: person))
        try context.commitChanges()
        person.relation = .acquaintance
        try context.commitChanges()

        let read = ModelContext(container)
        let saved = try XCTUnwrap(read.fetch(FetchDescriptor<Person>()).first)
        XCTAssertEqual(saved.name, "하늘")
        XCTAssertEqual(saved.likes, "바닐라라떼")
        XCTAssertEqual(saved.relation, .acquaintance)
        XCTAssertEqual(saved.memos.count, 1)
        XCTAssertEqual(saved.memories.count, 1)
        XCTAssertTrue(saved.matches("부산 라떼 도예"))
        XCTAssertFalse(saved.matches("부산 서울"))
        read.delete(saved)
        try read.commitChanges()
        let check = ModelContext(container)
        XCTAssertEqual(try check.fetchCount(FetchDescriptor<Memo>()), 0)
        XCTAssertEqual(try check.fetchCount(FetchDescriptor<MemoryEvent>()), 0)
    }
}
