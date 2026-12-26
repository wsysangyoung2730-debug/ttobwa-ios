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
