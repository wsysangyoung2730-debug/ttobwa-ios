import XCTest
@testable import Ttobwa

final class JournalMonthTests: XCTestCase {
    private let seoul = TimeZone(identifier: "Asia/Seoul")!

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(
            timeZone: seoul, year: year, month: month, day: day, hour: hour
        ))!
    }

    func testMonthIncludesStartExcludesNextMidnightAndKeepsEmptyDays() throws {
        let person = Person(name: "가을")
        person.metDate = date(2026, 1, 1, hour: 0)
        let note = Memo(text: "연말 약속", person: person)
        note.createdAt = date(2025, 12, 31, hour: 23)
        let next = Memo(text: "2월", person: person)
        next.createdAt = date(2026, 2, 1, hour: 0)
        person.memos = [note, next]
        let month = JournalMonth(people: [person], containing: date(2026, 1, 13), timeZone: seoul)

        XCTAssertEqual(month.leadingSpaces, 4)
        XCTAssertEqual(month.days.map(\.number), Array(1...31))
        XCTAssertEqual(month.totals, [.meeting: 1])
        XCTAssertEqual(month.days.first?.entries.map(\.id), [.meeting(person.id)])
        XCTAssertTrue(try XCTUnwrap(month.days.last).entries.isEmpty)
    }

    func testOverlappingMarkersAndSearchMatchTheFilteredJournal() {
        let person = Person(name: "다현")
        person.birthday = date(2000, 4, 2)
        person.metDate = date(2026, 4, 2)
        let note = Memo(text: "선물", person: person)
        note.createdAt = date(2026, 4, 2, hour: 6)
        person.memos = [note]
        let first = MemoryEvent(title: "바다 여행", date: date(2026, 4, 2), person: person)
        first.createdAt = date(2026, 8, 15)
        let last = MemoryEvent(title: "저녁 식사", date: date(2026, 4, 2), person: person)
        last.createdAt = date(2026, 8, 16)
        person.memories = [first, last]

        func month(_ filter: RecordFilter, _ query: String = "") -> JournalMonth {
            JournalMonth(people: [person], containing: date(2026, 4, 30),
                         filter: filter, query: query, timeZone: seoul)
        }
        let all = month(.all)
        XCTAssertEqual(all.days[1].counts, [.memo: 1, .memory: 2, .meeting: 1, .birthday: 1])
        XCTAssertEqual(all.days[1].entries.map(\.id), [.memory(last.id), .memory(first.id), .memo(note.id), .meeting(person.id)])
        XCTAssertEqual(month(.memories).totals, [.meeting: 1, .memory: 2])
        XCTAssertEqual(month(.all, "다현 여행").totals, [.memory: 1])
        XCTAssertEqual(month(.memos).totals, [.memo: 1])
        XCTAssertTrue(month(.memos, "여행").totals.isEmpty)
    }

    func testLeapBirthdayMovesOnlyInCommonYears() {
        let leap = Person(name: "가희")
        leap.birthday = date(2000, 2, 29)
        let regular = Person(name: "현우")
        regular.birthday = date(2000, 2, 28)
        let people = [leap, regular]
        let common = JournalMonth(people: people, containing: date(2026, 2, 1), timeZone: seoul)
        XCTAssertEqual(common.leadingSpaces, 0)
        XCTAssertEqual(common.days.count, 28)
        XCTAssertEqual(common.days.last?.birthdays.map(\.id), [regular.id, leap.id])
        XCTAssertEqual(common.days.last?.birthdays.map(\.observedEarly), [false, true])

        let leapYear = JournalMonth(people: people, containing: date(2028, 2, 29), timeZone: seoul)
        XCTAssertEqual(leapYear.days.count, 29)
        XCTAssertEqual(leapYear.days[27].birthdays.map(\.id), [regular.id])
        XCTAssertEqual(leapYear.days[28].birthdays.map(\.id), [leap.id])
        XCTAssertEqual(leapYear.days[28].birthdays.first?.observedEarly, false)
        XCTAssertEqual(leap.birthday, date(2000, 2, 29))
    }

    func testMonthPreservesAllDaysAcrossDaylightSavingChange() {
        let zone = TimeZone(identifier: "America/Los_Angeles")!
        for (number, length) in [(3, 31), (11, 30)] {
            let month = JournalMonth(people: [], containing: date(2026, number, 5), timeZone: zone)
            XCTAssertEqual(month.days.map { month.calendar.component(.day, from: $0.date) }, Array(1...length))
            XCTAssertTrue(month.days.allSatisfy { month.calendar.component(.hour, from: $0.date) == 12 })
        }
    }
}

extension JournalMonthTests {
    func testPlansAreShownOnDueDayWithTheirCompletionState() {
        let person = Person(name: "지안")
        let early = FollowUp(title: "세미나", dueAt: date(2027, 1, 1, hour: 9), person: person)
        let late = FollowUp(title: "기차", dueAt: date(2027, 1, 1, hour: 18), person: person)
        let old = FollowUp(title: "다과", dueAt: date(2026, 12, 31, hour: 23), person: person)
        late.completedAt = date(2027, 1, 2)
        person.followUps = [late, old, early]
        func month(_ filter: RecordFilter = .all, _ query: String = "") -> JournalMonth {
            JournalMonth(people: [person], containing: date(2027, 1, 20),
                         filter: filter, query: query, timeZone: seoul)
        }
        XCTAssertEqual(month().totals, [.followUp: 2])
        XCTAssertEqual(month().days[0].plans.map(\.id), [early.id, late.id])
        XCTAssertNotNil(month().days[0].plans[1].completedAt)
        XCTAssertTrue(month(.memories).totals.isEmpty)
        XCTAssertEqual(month(.all, "지안 기차").days[0].plans.map(\.id), [late.id])
    }

    func testSelectedDayDoesNotSlipToTomorrowAtNight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = seoul
        let day = date(2027, 5, 1)
        let late = date(2027, 5, 1, hour: 23)
        let selected = FollowUpDraft.suggestedTime(on: day, now: late, calendar: calendar)
        XCTAssertGreaterThan(selected, late)
        XCTAssertTrue(calendar.isDate(day, inSameDayAs: selected))
        XCTAssertEqual(FollowUpDraft.suggestedTime(on: day, now: day, calendar: calendar), date(2027, 5, 1, hour: 13))
        XCTAssertEqual(FollowUpDraft.suggestedTime(on: date(2027, 5, 2), now: day, calendar: calendar),
                       date(2027, 5, 2, hour: 10))
    }
}
