import XCTest
@testable import Ttobwa

final class TimelineYearTests: XCTestCase {
    private let seoul = TimeZone(identifier: "Asia/Seoul")!

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        let calendar = Calendar(identifier: .gregorian)
        let components = DateComponents(timeZone: seoul, year: year, month: month, day: day, hour: hour)
        return calendar.date(from: components)!
    }

    func testFirstMeetingFollowsProfileAndNeverCreatesAnEvent() {
        let person = Person(name: "민지")
        person.metPlace = "아카데미"
        XCTAssertTrue(TimelineYear.grouped(for: person).isEmpty)

        person.metDate = date(2026, 3, 12)
        let first = TimelineYear.grouped(for: person, timeZone: seoul)
        XCTAssertEqual(first.first?.entries.first?.title, "아카데미에서 첫 만남")

        person.metDate = date(2024, 8, 9)
        person.metPlace = ""
        let changed = TimelineYear.grouped(for: person, timeZone: seoul)
        XCTAssertEqual(changed.map(\.year), [2024])
        XCTAssertEqual(changed.first?.entries.first?.title, "첫 만남")
        XCTAssertEqual(changed.first?.entries.first?.id, first.first?.entries.first?.id)

        person.metDate = nil
        XCTAssertTrue(TimelineYear.grouped(for: person).isEmpty)
        XCTAssertTrue(person.memories.isEmpty)
    }

    func testBackdatedEventsAndEditsUseTheLocalCalendarYear() {
        let person = Person(name: "민지")
        let older = MemoryEvent(title: "여행", date: date(2025, 12, 31, hour: 23), person: person)
        let newer = MemoryEvent(title: "새해", date: date(2026, 1, 1, hour: 1), person: person)
        person.memories = [newer, older]

        let years = TimelineYear.grouped(for: person, timeZone: seoul)
        XCTAssertEqual(years.map(\.year), [2026, 2025])
        XCTAssertEqual(years.first?.entries.first?.title, "새해")

        newer.date = date(2025, 1, 1)
        let edited = TimelineYear.grouped(for: person, timeZone: seoul)
        XCTAssertEqual(edited.map(\.year), [2025])
        XCTAssertEqual(edited.first?.entries.map(\.title), ["여행", "새해"])
    }

    func testSameDayTiesKeepFirstMeetingAtTheEnd() {
        let person = Person(name: "민지")
        person.metDate = date(2026, 3, 12, hour: 21)
        let a = MemoryEvent(title: "A", date: date(2026, 3, 12, hour: 12), person: person)
        let b = MemoryEvent(title: "B", date: date(2026, 3, 12, hour: 9), person: person)
        a.createdAt = date(2026, 3, 13)
        b.createdAt = date(2026, 3, 14)
        person.memories = [a, b]

        let entries = TimelineYear.grouped(for: person, timeZone: seoul).first?.entries
        XCTAssertEqual(entries?.map(\.title), ["B", "A", "첫 만남"])
    }
}
