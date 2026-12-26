import XCTest
@testable import Ttobwa

final class ContactSelectionTests: XCTestCase {
    func testImportsOnlyEmptyFieldsAndNormalizesLeapDay() throws {
        let selection = ContactSelection(
            name: "새 이름", organization: " 기관 ", phones: ["+82 10 0000 0000"],
            birthday: DateComponents(year: 1996, month: 2, day: 29)
        )
        var draft = ProfileDraft(person: nil, initialRelation: .closeFriend)
        draft.name = "내 별명"
        draft.phone = "010-1111-1111"
        draft.quickMemo = "기억할 일"
        XCTAssertEqual(draft.fillFromContact(selection), ["소속", "생일"])
        XCTAssertEqual(draft.name, "내 별명")
        XCTAssertEqual(draft.phone, "010-1111-1111")
        XCTAssertEqual(draft.organization, "기관")
        XCTAssertEqual(draft.birthday, MonthDay.date(month: 2, day: 29))
        XCTAssertEqual(draft.relation, .closeFriend)
        XCTAssertEqual(draft.quickMemo, "기억할 일")
        XCTAssertTrue(draft.canSave)
    }

    func testInvalidDatesAndNonGregorianBirthdaysAreNotConverted() {
        for components in [
            DateComponents(month: 2, day: 30),
            DateComponents(month: 15, day: 1),
            DateComponents(day: 12),
            DateComponents(calendar: Calendar(identifier: .chinese), month: 1, day: 15)
        ] {
            let contact = ContactSelection(name: "", organization: "", phones: [], birthday: components)
            XCTAssertNil(contact.birthday)
            XCTAssertTrue(contact.skippedBirthday)
        }
        let lunarOnly = ContactSelection(name: "", organization: "", phones: [], birthday: nil,
                                         hasAlternateBirthday: true)
        XCTAssertNil(lunarOnly.birthday)
        XCTAssertTrue(lunarOnly.skippedBirthday)
    }

    func testCancelLeavesAllFieldsUnchanged() {
        var draft = ProfileDraft(person: nil)
        draft.metPlace = "전시회"
        let original = draft
        XCTAssertTrue(draft.fillFromContact(nil).isEmpty)
        XCTAssertEqual(draft, original)
    }

    func testPhoneOptionsRemoveInvalidValuesAndPreferFirstUniqueNumber() {
        let contact = ContactSelection(
            name: "이름", organization: "", phones: [
                "123;456", "010‑0000‑0000", "+82 10 0000 0000", "02-000-0000"
            ], birthday: nil
        )
        XCTAssertEqual(contact.phones, ["010-0000-0000", "02-000-0000"])
        var draft = ProfileDraft(person: nil)
        draft.fillFromContact(contact)
        XCTAssertEqual(draft.phone, "010-0000-0000")
        XCTAssertEqual(draft.name, "이름")
        XCTAssertTrue(draft.canSave)
    }

    func testDuplicateDetectionBySpacedNameAndLocalOrInternationalNumber() {
        let person = Person(name: "김 이름")
        person.phone = "010-0000-0000"
        var draft = ProfileDraft(person: nil)
        draft.name = "김이름"
        XCTAssertTrue(draft.duplicates(person))
        draft.name = "다른 이름"
        XCTAssertFalse(draft.duplicates(person))
        draft.phone = "+82 (10) 0000 0000"
        XCTAssertTrue(draft.duplicates(person))
    }
}
