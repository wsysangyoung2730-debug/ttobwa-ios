import SwiftData
import XCTest
@testable import Ttobwa

final class MemoStoreTests: XCTestCase {
    func testTextSurvivesSuggestionAndEdit() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "지민")
        context.insert(person)
        person.likes = "고양이"
        let original = "  아이스 라떼를 좋아하고\n요즘 수영을 배우고 있어요.  "
        let changes = MemoProfile(person: person)
            .applying(MemoParser.suggestions(in: original).filter { $0.field == .likes })
        try MemoStore.save(
            text: original, pinned: true, profile: changes.profile,
            memo: nil, person: person, in: context
        )
        let memo = try XCTUnwrap(person.memos.first)
        XCTAssertEqual(memo.text, original)
        XCTAssertEqual(person.likes, "고양이, 아이스 라떼")
        XCTAssertTrue(person.hobbies.isEmpty)
        XCTAssertTrue(memo.isPinned)
        let created = memo.createdAt
        try MemoStore.save(
            text: "지금은 우유를 좋아해요.", pinned: false, profile: nil,
            memo: memo, person: person, in: context
        )
        let verification = ModelContext(container)
        let saved = try verification.fetch(FetchDescriptor<Memo>())
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.createdAt, created)
        XCTAssertEqual(saved.first?.text, "지금은 우유를 좋아해요.")
        XCTAssertEqual(saved.first?.isPinned, false)
        XCTAssertEqual(saved.first?.person?.likes, "고양이, 아이스 라떼")
    }

    func testEmptyAndUnrelatedMemoRejectedBeforeMutation() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "지민")
        let other = Person(name: "정민")
        let memo = Memo(text: "원래 내용", person: other)
        context.insert(person)
        context.insert(other)
        context.insert(memo)
        try context.save()
        for (text, existing) in [("  \n", nil), ("다른 내용", memo)] {
            XCTAssertThrowsError(try MemoStore.save(
                text: text, pinned: true, profile: nil,
                memo: existing, person: person, in: context
            ))
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(person.memos.isEmpty)
        XCTAssertEqual(memo.text, "원래 내용")
    }
}

extension MemoStoreTests {
    func testProfileUpdatesOnlySelectedLabeledFieldsAndRetainsMemoSource() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "민하")
        person.organization = "원래 소속"
        context.insert(person)
        let text = "회사: 새 소속\n직무: 연구원\n인스타: @ice.cream\n전화번호: 010-0000-0000"
        let selected = MemoParser.suggestions(in: text).filter { $0.field != .organization }
        let profile = MemoProfile(person: person).applying(selected).profile
        try MemoStore.save(text: text, pinned: false, profile: profile, memo: nil, person: person, in: context)
        let verification = ModelContext(container)
        let restored = try XCTUnwrap(verification.fetch(FetchDescriptor<Person>()).first)
        XCTAssertEqual(restored.organization, "원래 소속")
        XCTAssertEqual(restored.occupation, "연구원")
        XCTAssertEqual(restored.instagram, "ice.cream")
        XCTAssertEqual(restored.phone, "010-0000-0000")
        XCTAssertEqual(restored.memos.first?.text, text)
    }
}
