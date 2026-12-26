import SwiftData
import XCTest
@testable import Ttobwa

final class RecordSearchTests: XCTestCase {
    func testNameInitialsSupportBothHangulJamoForms() {
        let person = Person(name: "김 민지")
        person.occupation = "디자이너"
        for input in ["ㄱㅁㅈ", "ㄱ ㅁ ㅈ", "ㅁㅈ", "ᄀᄆᄌ", "김민지", "ㄱㅁㅈ 디자이너"] {
            XCTAssertTrue(person.matches(input), input)
        }
        XCTAssertFalse(person.matches("ㄱㅈㅁ"))
        XCTAssertFalse(person.matches("ㄷㅈㅇㄴ"))
        XCTAssertTrue(Person(name: "쌍둥이").matches("ㅆㄷㅇ"))
    }

    func testNumbersIgnoreDelimitersAndSupportKoreanCountryCode() {
        let person = Person(name: "테스트")
        person.phone = "+82 (10) 1234-0000"
        for input in ["01012340000", "1234-0000", "010 1234 0000", "+82 10 1234 0000", "테스트 0000"] {
            XCTAssertTrue(person.matches(input), input)
        }
        XCTAssertFalse(person.matches("01012349999"))
        XCTAssertFalse(person.matches("..."))
        person.phone = "010-1234-0000"
        XCTAssertTrue(person.matches("+821012340000"))
    }

    func testSpacesAndEnglishSearchAcrossFields() {
        let person = Person(name: "Jin")
        person.organization = "Reading Club"
        person.likes = "아이스 바닐라 라떼"
        XCTAssertTrue(person.matches("\n  "))
        XCTAssertTrue(person.matches("readingclub jin"))
        XCTAssertTrue(person.matches("  바닐라라떼  CLUB  "))
        XCTAssertFalse(person.matches("jin baseball"))
    }

    func testRecordsMatchWithinOneEntryAndPeopleAcrossEntries() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "윤슬")
        context.insert(person)
        let note = Memo(text: "도예 수업", person: person)
        context.insert(note)
        context.insert(MemoryEvent(title: "여름 여행", date: .now, person: person))
        try context.commitChanges()
        XCTAssertTrue(person.matches("도예 여행"))
        XCTAssertTrue(JournalEntry.feed([person], query: "도예 여행").isEmpty)
        XCTAssertEqual(JournalEntry.feed([person], query: "ㅇㅅ 도예수업").map(\.id), [.memo(note.id)])
        XCTAssertTrue(RecordSearch("수업 도예").containsAllWords(in: note.text))
    }
}

extension RecordSearchTests {
    func testMeetingOnlyUsesFirstMeeting() {
        let person = Person(name: "하늘")
        person.metPlace = "포항 공방"
        person.metDate = .now
        person.organization = "부산 독서 모임"
        XCTAssertTrue(person.matches("포항에서 만난 사람"))
        XCTAssertTrue(person.matches("포항 공방에서 처음 만난 지인"))
        XCTAssertFalse(person.matches("부산에서 만난 사람"))
        XCTAssertEqual(JournalEntry.feed([person], query: "포항에서 만난 사람").map(\.id), [.meeting(person.id)])
    }

    func testHobbiesAndRelationshipRestrictions() {
        let person = Person(name: "다온")
        person.hobbies = "수영, 클라이밍, 보안"
        person.likes = "아이스 바닐라라떼, 가을"
        person.relation = .closeFriend
        XCTAssertTrue(person.matches("클라이밍 좋아하는 친구"))
        XCTAssertTrue(person.matches("아이스 바닐라 라떼를 좋아하는 친한 친구"))
        XCTAssertTrue(person.matches("가을 좋아하는 사람"))
        XCTAssertTrue(person.matches("보안 좋아하는 사람"))
        XCTAssertFalse(person.matches("클라이밍 좋아하는 지인"))
        person.relation = .friend
        XCTAssertFalse(person.matches("클라이밍 좋아하는 친한 친구"))
        person.dislikes = "클라이밍"
        XCTAssertFalse(person.matches("클라이밍 좋아하는 사람"))
    }

    func testNegativePhrasesUseStructuredPreferences() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let person = Person(name: "별")
        context.insert(person)
        context.insert(Memo(text: "해산물을 안 좋아하는 사람. 커피도 좋아하지 않는다.", person: person))
        try context.commitChanges()
        XCTAssertFalse(person.matches("해산물을 좋아하는 사람"))
        XCTAssertFalse(person.matches("해산물을 싫어하는 사람"))
        XCTAssertFalse(person.matches("커피를 좋아하는 사람"))
        XCTAssertTrue(JournalEntry.feed([person], query: "해산물을 좋아하는 사람").isEmpty)
        XCTAssertFalse(RecordSearch("해산물을 좋아하는 사람").containsAllWords(in: "해산물을 안 좋아하는 사람"))
        person.dislikes = "해산물"
        person.likes = "홍차"
        for query in ["해산물을 싫어하는 사람", "해산물 안 좋아하는 사람", "해산물을 좋아하지 않는 사람", "해산물을 별로 안 좋아하는 사람"] {
            XCTAssertTrue(person.matches(query), query)
        }
        XCTAssertFalse(person.matches("해산물을 좋아하는 사람"))
        XCTAssertFalse(person.matches("홍차를 안 좋아하는 사람"))
        XCTAssertTrue(person.matches("홍차를 좋아하는 사람"))
        XCTAssertTrue(person.matches("해산물 커피"))
    }
}
