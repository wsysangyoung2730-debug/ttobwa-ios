import Foundation
import SwiftData
import XCTest
@testable import Ttobwa

final class BackupTests: XCTestCase {
    private func makeStore() throws -> BackupStore {
        try BackupStore(container: Storage.makeContainer(inMemory: true))
    }

    private func sample() throws -> Data {
        let source = try makeStore()
        let context = ModelContext(source.container)
        let person = Person(name: "테스트")
        person.relation = .closeFriend
        person.isFavorite = true
        person.photo = try XCTUnwrap(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        person.likes = "산책"
        person.mbti = "INTP"
        person.metDate = Date(timeIntervalSince1970: 1_700_000_000)
        context.insert(person)
        let note = Memo(text: "  원문 유지\n", person: person)
        note.isPinned = true
        context.insert(note)
        let event = MemoryEvent(title: "첫 여행", date: .now, person: person)
        event.details = "다시 가기"
        event.photo = person.photo
        context.insert(event)
        try context.save()
        return try source.export()
    }

    func testRoundTripPreservesChildrenDatesAndPhotos() throws {
        let archive = try BackupArchive.decode(sample())
        let store = try makeStore()
        let plan = try store.preview(archive)
        XCTAssertEqual([plan.people, plan.memos, plan.memories, plan.skipped], [1, 1, 1, 0])
        try store.restore(plan)
        let restored = try BackupArchive.decode(store.export())
        let original = try XCTUnwrap(archive.people.first)
        let profile = try XCTUnwrap(restored.people.first)
        XCTAssertEqual(profile.id, original.id)
        XCTAssertEqual(profile.relation, Relation.closeFriend.rawValue)
        XCTAssertTrue(profile.isFavorite)
        XCTAssertEqual(profile.metDate, original.metDate)
        XCTAssertEqual(profile.photo, original.photo)
        XCTAssertEqual(profile.likes, "산책")
        XCTAssertEqual(profile.mbti, "INTP")
        XCTAssertEqual(profile.memos.first?.id, original.memos.first?.id)
        XCTAssertEqual(profile.memos.first?.text, "  원문 유지\n")
        XCTAssertEqual(profile.memos.first?.isPinned, true)
        XCTAssertEqual(profile.memories.first?.date, original.memories.first?.date)
        XCTAssertEqual(profile.memories.first?.details, "다시 가기")
        XCTAssertEqual(profile.memories.first?.photo, original.photo)
    }

    func testRepeatedRestoreSkipsPersonAndPreservesChanges() throws {
        let archive = try BackupArchive.decode(sample())
        let store = try makeStore()
        let plan = try store.preview(archive)
        try store.restore(plan)
        let context = ModelContext(store.container)
        let person = try XCTUnwrap(context.fetch(FetchDescriptor<Person>()).first)
        person.name = "기존 정보"
        try context.save()
        let second = try store.preview(archive)
        XCTAssertEqual([second.people, second.memos, second.memories, second.skipped], [0, 0, 0, 1])
        try store.restore(second)
        XCTAssertThrowsError(try store.restore(plan)) { XCTAssertEqual($0 as? BackupFailure, .changed) }
        let data = try BackupArchive.decode(store.export())
        XCTAssertEqual(data.people.map(\.name), ["기존 정보"])
        XCTAssertEqual(data.people.first?.memos.count, 1)
    }

    func testChildIDConflictAfterPreviewAbortsWithoutInserts() throws {
        let archive = try BackupArchive.decode(sample())
        let store = try makeStore()
        let plan = try store.preview(archive)
        let context = ModelContext(store.container)
        let existing = Person(name: "기존")
        context.insert(existing)
        let memo = Memo(text: "기존 메모", person: existing)
        memo.id = try XCTUnwrap(archive.people.first?.memos.first?.id)
        context.insert(memo)
        try context.save()
        XCTAssertThrowsError(try store.restore(plan)) { XCTAssertEqual($0 as? BackupFailure, .conflict) }
        XCTAssertThrowsError(try store.preview(archive))
        let data = try BackupArchive.decode(store.export())
        XCTAssertEqual(data.people.map(\.name), ["기존"])
        XCTAssertEqual(data.people.first?.memos.first?.text, "기존 메모")
    }

    func testDecoderRejectsUnknownVersionDuplicateIDsAndBrokenImage() throws {
        let data = try sample()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let first = try XCTUnwrap((object["people"] as? [[String: Any]])?.first)
        object["version"] = 99
        XCTAssertThrowsError(try BackupArchive.decode(JSONSerialization.data(withJSONObject: object))) {
            XCTAssertEqual($0 as? BackupFailure, .unsupported)
        }
        object["version"] = BackupArchive.currentVersion
        object["people"] = [first, first]
        XCTAssertThrowsError(try BackupArchive.decode(JSONSerialization.data(withJSONObject: object)))
        var damaged = first
        damaged["photo"] = Data("bad".utf8).base64EncodedString()
        object["people"] = [damaged]
        XCTAssertThrowsError(try BackupArchive.decode(JSONSerialization.data(withJSONObject: object)))
        XCTAssertThrowsError(try BackupArchive.decode(Data("{}".utf8)))
    }

    func testReadsLocalFileAndRejectsOversizedInput() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try sample().write(to: url)
        XCTAssertEqual(try BackupArchive.readContents(of: url).people.count, 1)

        let file = try FileHandle(forWritingTo: url)
        try file.truncate(atOffset: UInt64(BackupArchive.maxBytes + 1))
        try file.close()
        XCTAssertThrowsError(try BackupArchive.readContents(of: url)) {
            XCTAssertEqual($0 as? BackupFailure, .tooLarge)
        }
    }

    func testEmptyStoreDoesNotExport() throws {
        let store = try makeStore()
        XCTAssertThrowsError(try store.export()) { XCTAssertEqual($0 as? BackupFailure, .empty) }
    }
}
