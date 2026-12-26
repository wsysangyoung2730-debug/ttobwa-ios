import XCTest
@testable import Ttobwa

final class AnniversaryDigestTests: XCTestCase {
    private let seoul = TimeZone(identifier: "Asia/Seoul")!

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        let calendar = Calendar(identifier: .gregorian)
        return calendar.date(from: DateComponents(timeZone: seoul, year: year, month: month, day: day, hour: hour))!
    }

    func testUpcomingBirthdaysIncludeTodayThroughNextWeekAcrossNewYear() {
        let today = Person(name: "오늘")
        today.birthday = date(2000, 12, 26)
        let next = Person(name: "내년")
        next.birthday = date(2000, 1, 2)
        let later = Person(name: "다음 주말")
        later.birthday = date(2000, 1, 3)
        let past = Person(name: "어제")
        past.birthday = date(2000, 12, 25)
        let result = AnniversaryDigest(
            people: [later, next, Person(name: "미입력"), past, today],
            today: date(2026, 12, 26, hour: 23), timeZone: seoul
        )

        XCTAssertEqual(result.birthdays.map(\.id), [today.id, next.id])
        XCTAssertEqual(result.birthdays.map(\.daysAway), [0, 7])
        XCTAssertTrue(result.recollections.isEmpty)
    }

    func testLeapBirthdayUsesFeb28OnlyInNonLeapYearsWithoutChangingTheProfile() {
        let person = Person(name: "윤희")
        person.birthday = date(2000, 2, 29)
        person.metDate = date(2020, 2, 29)

        let regular = AnniversaryDigest(people: [person], today: date(2026, 2, 28), timeZone: seoul)
        XCTAssertEqual(regular.birthdays.first?.daysAway, 0)
        XCTAssertEqual(regular.birthdays.first?.observedEarly, true)
        XCTAssertEqual(regular.birthdays.first?.date, date(2000, 2, 29))
        XCTAssertTrue(regular.recollections.isEmpty)

        let leap = AnniversaryDigest(people: [person], today: date(2028, 2, 28), timeZone: seoul)
        XCTAssertEqual(leap.birthdays.first?.daysAway, 1)
        XCTAssertEqual(leap.birthdays.first?.observedEarly, false)
        let actual = AnniversaryDigest(people: [person], today: date(2028, 2, 29), timeZone: seoul)
        XCTAssertEqual(actual.birthdays.first?.daysAway, 0)
        XCTAssertEqual(actual.recollections.first?.yearsAgo, 8)
        XCTAssertEqual(person.birthday, date(2000, 2, 29))
    }

    func testPastTodayIncludesMeetingAndMemoriesOnTheSameLocalDayOnly() {
        let person = Person(name: "민지")
        person.metDate = date(2021, 1, 1, hour: 1)
        person.metPlace = "포항"
        let lastYear = MemoryEvent(title: "일출", date: date(2025, 1, 1, hour: 23), person: person)
        person.memories = [
            MemoryEvent(title: "올해", date: date(2026, 1, 1), person: person),
            lastYear,
            MemoryEvent(title: "다른 날", date: date(2024, 1, 2), person: person),
            MemoryEvent(title: "내년", date: date(2027, 1, 1), person: person)
        ]
        let result = AnniversaryDigest(people: [person], today: date(2026, 1, 1, hour: 0), timeZone: seoul)
        XCTAssertEqual(result.recollections.map(\.id), [.memory(lastYear.id), .firstMeeting(person.id)])
        XCTAssertEqual(result.recollections.map(\.yearsAgo), [1, 5])
        XCTAssertEqual(result.recollections.map(\.title), ["일출", "첫 만남 · 포항"])
        XCTAssertTrue(result.birthdays.isEmpty)
    }

    func testDaylightSavingDoesNotChangeDaysAway() {
        let person = Person(name: "봄")
        let timeZone = TimeZone(identifier: "America/Los_Angeles")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        person.birthday = calendar.date(from: DateComponents(year: 2000, month: 3, day: 9, hour: 12))
        let today = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 23))!
        let result = AnniversaryDigest(people: [person], today: today, timeZone: timeZone)
        XCTAssertEqual(result.birthdays.first?.daysAway, 1)
    }
}
