import SwiftData
import XCTest
@testable import Ttobwa

final class MemoryDraftTests: XCTestCase {
    func testMemorySaveEditAndRemovePhotoKeepTheSameEvent() throws {
        let storage = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(storage)
        let person = Person(name: "민지")
        context.insert(person)
        var draft = MemoryDraft(person: person, source: .memory(nil))
        draft.title = "  \n "
        XCTAssertFalse(draft.canSave)
        draft.title = "  첫 부산 여행  "
        draft.place = "  광안리 "
        draft.details = "밤바다를 봤다.\n"
        draft.photo = Data([1, 2, 3])
        try draft.save(for: person, in: context)

        XCTAssertEqual(person.memories.count, 1)
        let event = try XCTUnwrap(person.memories.first)
        XCTAssertEqual(event.title, "첫 부산 여행")
        XCTAssertEqual(event.place, "광안리")
        XCTAssertEqual(event.details, "밤바다를 봤다.")
        XCTAssertEqual(event.photo, draft.photo)
        XCTAssertEqual(Calendar.current.component(.hour, from: event.date), 12)
        XCTAssertEqual(event.updatedAt, person.updatedAt)

        var edit = MemoryDraft(person: person, source: .memory(event))
        edit.title = "두 번째 부산 여행"
        edit.photo = nil
        edit.date = Date(timeIntervalSince1970: 1_575_043_200)
        XCTAssertEqual(event.title, "첫 부산 여행")
        try edit.save(for: person, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MemoryEvent>()), 1)
        XCTAssertEqual(person.memories.first?.id, event.id)
        XCTAssertTrue(Calendar.current.isDate(event.date, inSameDayAs: edit.date))
        XCTAssertEqual(event.title, "두 번째 부산 여행")
        XCTAssertNil(event.photo)
    }

    func testCalendarDatePrefillsANewMemoryWithoutOverridingSavedDates() throws {
        let context = ModelContext(try Storage.makeContainer(inMemory: true))
        let person = Person(name: "해준")
        context.insert(person)
        let selected = Date(timeIntervalSince1970: 1_700_000_000)
        var draft = MemoryDraft(person: person, source: .memory(nil), initialDate: selected)
        XCTAssertTrue(Calendar.current.isDate(draft.date, inSameDayAs: selected))
        draft.title = "사진전"
        try draft.save(for: person, in: context)

        let event = try XCTUnwrap(person.memories.first)
        let editing = MemoryDraft(person: person, source: .memory(event), initialDate: .now)
        XCTAssertTrue(Calendar.current.isDate(editing.date, inSameDayAs: selected))
        let month = JournalMonth(people: [person], containing: selected)
        let day = month.days.first { month.calendar.isDate($0.date, inSameDayAs: selected) }
        XCTAssertEqual(day?.entries.map(\.id), [.memory(event.id)])
    }

    func testFirstMeetingSavesOnlyToProfileAndDateCanBeCleared() throws {
        let storage = try Storage.makeContainer(inMemory: true)
        let context = ModelContext(storage)
        let person = Person(name: "민지")
        person.metDate = .now
        context.insert(person)

        var draft = MemoryDraft(person: person, source: .firstMeeting)
        draft.place = " 포항 "
        draft.details = "  친구 소개 "
        try draft.save(for: person, in: context)
        XCTAssertEqual(person.metPlace, "포항")
        XCTAssertEqual(person.metContext, "친구 소개")
        let date = try XCTUnwrap(person.metDate)
        XCTAssertEqual(Calendar.current.component(.hour, from: date), 12)
        XCTAssertEqual(TimelineYear.grouped(for: person).first?.entries.count, 1)
        draft.hasDate = false
        try draft.save(for: person, in: context)
        XCTAssertNil(person.metDate)
        XCTAssertEqual(person.metPlace, "포항")
        XCTAssertTrue(TimelineYear.grouped(for: person).isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MemoryEvent>()), 0)
    }
}
