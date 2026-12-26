import XCTest
@testable import Ttobwa

final class ProfileTests: XCTestCase {
    func testAvatarUsesGivenNameOrNicknameInitial() {
        XCTAssertEqual(Person(name: "김 민지").monogram, "민")
        XCTAssertEqual(Person(name: "민지").monogram, "민")
        XCTAssertEqual(Person(name: "mina").monogram, "M")
        XCTAssertEqual(Person(name: "J").monogram, "J")
    }

    func testMinimumProfileOnlyNeedsNonblankName() {
        var draft = ProfileDraft(person: nil)
        draft.name = "    \n"
        XCTAssertFalse(draft.canSave)
        draft.name = " 별명 "
        XCTAssertTrue(draft.canSave)
        XCTAssertEqual(draft.relation, .acquaintance)
    }

    func testEditingRelationshipKeepsHiddenValuesAndDefersWrites() {
        let person = Person(name: "테스트")
        person.relation = .closeFriend
        person.likes = "라떼"
        person.mbti = "ENFP"
        person.birthday = MonthDay.date(month: 6, day: 18)
        var draft = ProfileDraft(person: person)
        draft.relation = .acquaintance
        draft.name = " 변경된 이름 "
        XCTAssertEqual(person.relation, .closeFriend)
        XCTAssertEqual(person.name, "테스트")
        draft.apply(to: person)
        XCTAssertEqual(person.name, "변경된 이름")
        XCTAssertEqual(person.relation, .acquaintance)
        XCTAssertEqual(person.likes, "라떼")
        XCTAssertEqual(person.mbti, "ENFP")
        XCTAssertEqual(person.birthday, MonthDay.date(month: 6, day: 18))
    }

    func testBirthdaySupportsLeapDayAndShorterMonths() throws {
        let leapDay = try XCTUnwrap(MonthDay.date(month: 2, day: 31))
        XCTAssertEqual(MonthDay.month(of: leapDay), 2)
        XCTAssertEqual(MonthDay.day(of: leapDay), 29)
        let april = try XCTUnwrap(MonthDay.date(month: 4, day: 31))
        XCTAssertEqual(MonthDay.day(of: april), 30)
    }

    func testFirstMeetingNormalizesTimeWithoutChangingLocalDay() throws {
        var draft = ProfileDraft(person: nil)
        draft.name = "테스트"
        let before = Date.now
        draft.metDate = before
        let person = Person(name: "")
        draft.apply(to: person)
        let after = try XCTUnwrap(person.metDate)
        XCTAssertTrue(Calendar.current.isDate(before, inSameDayAs: after))
        XCTAssertEqual(Calendar.current.component(.hour, from: after), 12)
    }

    func testInstagramAcceptsUsernamesAndStripsTracking() {
        XCTAssertEqual(ProfileContact.handle(" @tea.lover_3 "), "tea.lover_3")
        XCTAssertEqual(ProfileContact.instagramURL("https://instagram.com/tea.lover_3/?igsh=secret")?.absoluteString,
                       "https://www.instagram.com/tea.lover_3/")
        for invalid in ["@", "me..me", "a/b", "https://instagram.com.evil.example/tea",
                        "https://instagram.com/p/123/", "https://someone@instagram.com/tea", "tel:123"] {
            XCTAssertNil(ProfileContact.instagramURL(invalid))
        }
    }

    func testPhoneNumbersCannotContainCommands() {
        XCTAssertEqual(ProfileContact.phoneURL(" +82 (10) 1234-5678 ")?.absoluteString, "tel:+821012345678")
        for invalid in ["tel:123", "010#1", "*1234", "123;456", "123+456", "１２３"] {
            XCTAssertNil(ProfileContact.phoneURL(invalid))
        }
    }

    func testRelationFilterAndSortingWithUnknownFirstMeeting() {
        let first = Person(name: "A")
        first.relation = .friend
        first.hobbies = "등산"
        let second = Person(name: "B")
        second.metDate = .now
        second.hobbies = "등산"
        let all = [first, second]
        let matches = PeopleOrder.name.sorted(all, relation: .friend, query: "등산")
        XCTAssertEqual(matches.map(\.id), [first.id])
        let sorted = PeopleOrder.met.sorted(all, relation: nil, query: "")
        XCTAssertEqual(sorted.map(\.id), [second.id, first.id])
    }
}
