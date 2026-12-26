import SwiftData
import XCTest
@testable import Ttobwa

final class SecureBackupTests: XCTestCase {
    private let phrase = "다음에 함께 걸을 바닷가 123"

    private func sample() throws -> Data {
        let store = try BackupStore(container: Storage.makeContainer(inMemory: true))
        let context = ModelContext(store.container)
        let person = Person(name: "느티나무")
        person.circles = ["산책 모임"]
        context.insert(person)
        let task = FollowUp(title: "산책 약속", dueAt: Date.now.addingTimeInterval(3600), person: person)
        task.wantsAlert = true
        context.insert(task)
        context.insert(Memo(text: "보리차와 유자차", person: person))
        try context.commitChanges()
        return try store.export()
    }

    func testNewBackupToFileAndRestoreOnlyAfterPreview() throws {
        let json = try sample()
        let encrypted = try SecureBackup.seal(json, password: phrase)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ttobwa")
        defer { try? FileManager.default.removeItem(at: url) }
        try encrypted.write(to: url)
        let file = try BackupArchive.readBytes(of: url)
        let backup = try XCTUnwrap(SecureBackup(detecting: file))
        let target = try BackupStore(container: Storage.makeContainer(inMemory: true))
        let preview = try target.preview(backup.open(password: phrase.decomposedStringWithCanonicalMapping))
        XCTAssertEqual(preview.people, 1)
        XCTAssertEqual(preview.memos, 1)
        XCTAssertEqual(preview.followUps, 1)
        XCTAssertThrowsError(try target.export()) { XCTAssertEqual($0 as? BackupFailure, .empty) }
        try target.restore(preview)
        let restored = try XCTUnwrap(BackupArchive.decode(target.export()).people.first)
        XCTAssertEqual(restored.name, "느티나무")
        XCTAssertEqual(restored.circles, ["산책 모임"])
        XCTAssertEqual(restored.followUps?.first?.title, "산책 약속")
        XCTAssertEqual(restored.memos.first?.text, "보리차와 유자차")
    }

    func testFreshRandomnessAndNoClearTextInExport() throws {
        let json = try sample()
        let one = try SecureBackup.seal(json, password: phrase)
        let two = try SecureBackup.seal(json, password: phrase)
        XCTAssertNotEqual(one, two)
        XCTAssertNil(one.range(of: Data(phrase.utf8)))
        XCTAssertNil(one.range(of: Data("보리차와 유자차".utf8)))
        XCTAssertNil(one.range(of: Data(BackupArchive.signature.utf8)))
        XCTAssertThrowsError(try BackupArchive.decode(one))
    }

    func testMistypedPasswordAndCorruptFileFailBeforeDecoding() throws {
        var file = try SecureBackup.seal(sample(), password: phrase)
        let original = try XCTUnwrap(SecureBackup(detecting: file))
        XCTAssertThrowsError(try original.open(password: phrase + " ")) {
            XCTAssertEqual($0 as? BackupFailure, .unlock)
        }
        file[file.endIndex - 1] ^= 1
        let damaged = try XCTUnwrap(SecureBackup(detecting: file))
        XCTAssertThrowsError(try damaged.open(password: phrase)) {
            XCTAssertEqual($0 as? BackupFailure, .unlock)
        }
    }

    func testChecksVersionAndSizeBeforeRequestingPassword() throws {
        XCTAssertThrowsError(try SecureBackup(detecting: Data("TTOBWA".utf8) + [99])) {
            XCTAssertEqual($0 as? BackupFailure, .unsupported)
        }
        XCTAssertThrowsError(try SecureBackup(detecting: Data("TTOBWA".utf8) + [1])) {
            XCTAssertEqual($0 as? BackupFailure, .damaged)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let file = try FileHandle(forWritingTo: url)
        try file.truncate(atOffset: UInt64(SecureBackup.maxFileBytes + 1))
        try file.close()
        XCTAssertThrowsError(try BackupArchive.readBytes(of: url)) {
            XCTAssertEqual($0 as? BackupFailure, .tooLarge)
        }
    }

    func testRejectsShortBlankAndOversizedNewPasswords() {
        for invalid in ["", "            ", "12345678901    ", String(repeating: "a", count: 1025)] {
            XCTAssertThrowsError(try SecureBackup.seal(Data([0]), password: invalid)) {
                XCTAssertEqual($0 as? BackupFailure, .password)
            }
        }
    }

    func testLegacyJSONStillUsesStandardDecode() throws {
        let json = try sample()
        XCTAssertNil(try SecureBackup(detecting: json))
        XCTAssertEqual(try BackupArchive.decode(json).people.count, 1)
    }
}
