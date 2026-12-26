import XCTest
@testable import Ttobwa

final class MeetingBriefTests: XCTestCase {
    func testEmptyWhenThereAreOnlyUnpinnedNotesFirstMeetingAndFuturePlans() {
        let person = Person(name: "민지")
        person.metDate = .distantPast
        person.memos = [Memo(text: "일반 메모", person: person)]
        person.memories = [MemoryEvent(title: "다음 여행", date: .distantFuture, person: person)]
        XCTAssertTrue(MeetingBrief(person: person).isEmpty)
    }

    func testTwoMostRecentlyUpdatedPinsAppearFirst() {
        let person = Person(name: "민지")
        person.memos = [1, 4, 2, 3].map { index in
            let memo = Memo(text: String(index), person: person)
            memo.isPinned = index != 4
            memo.updatedAt = Date(timeIntervalSince1970: Double(index))
            return memo
        }
        let brief = MeetingBrief(person: person)
        XCTAssertEqual(brief.pinned.map(\.text), ["3", "2"])
        XCTAssertFalse(brief.isEmpty)
    }

    func testLatestSharedDayIncludesTodayAndBreaksTiesByCreationTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Seoul"))
        let morning = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 7)))
        let noon = morning.addingTimeInterval(5 * 3600)
        let person = Person(name: "민지")
        let first = MemoryEvent(title: "아침", date: noon, person: person)
        let second = MemoryEvent(title: "산책", date: noon, person: person)
        first.createdAt = morning
        second.createdAt = morning.addingTimeInterval(30)
        person.memories = [
            second, first,
            MemoryEvent(title: "내일", date: noon.addingTimeInterval(86400), person: person),
            MemoryEvent(title: "어제", date: noon.addingTimeInterval(-86400), person: person)
        ]
        let brief = MeetingBrief(person: person, today: morning, calendar: calendar)
        XCTAssertEqual(brief.latest?.id, second.id)
        XCTAssertFalse(brief.isEmpty)
    }
}
