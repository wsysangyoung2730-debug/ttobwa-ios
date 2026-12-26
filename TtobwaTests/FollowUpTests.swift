import Foundation
import SwiftData
import XCTest
@testable import Ttobwa

final class FollowUpTests: XCTestCase {
    private var cal: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return cal
    }

    private var now: Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 15))!
    }

    func testBoundariesAndSorting() {
        let person = Person(name: "민서")
        func due(_ days: Int, _ hour: Int) -> FollowUp {
            let base = cal.date(byAdding: .day, value: days, to: now)!
            let time = cal.date(bySettingHour: hour, minute: 0, second: 0, of: base)!
            return FollowUp(title: "연락", dueAt: time, person: person)
        }
        let today = due(0, 15), late = due(0, 14), tomorrow = due(1, 0)
        let later = due(8, 0), last = due(7, 23), done = due(-1, 0)
        done.completedAt = now
        let agenda = FollowUpAgenda([last, later, today, done, tomorrow, late], now: now, calendar: cal)
        XCTAssertEqual(agenda[.late], [late])
        XCTAssertEqual(agenda[.today], [today])
        XCTAssertEqual(agenda[.soon], [tomorrow, last])
        XCTAssertEqual(agenda[.later], [later])
        XCTAssertEqual(agenda.finished, [done])
        XCTAssertEqual(agenda.badge, 2)
    }

    func testNoEmptyOrExpiredAlertAndNoCrossPersonEdits() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        let owner = Person(name: "한별"), other = Person(name: "하늘")
        ctx.insert(owner)
        ctx.insert(other)
        var draft = FollowUpDraft(suggestion: "  ", now: now, calendar: cal)
        XCTAssertThrowsError(try draft.save(person: owner, editing: nil, now: now, in: ctx))
        draft.title = "  책 돌려주기 "
        draft.wantsAlert = true
        draft.dueAt = now
        XCTAssertThrowsError(try draft.save(person: owner, editing: nil, now: now, in: ctx))
        XCTAssertTrue(owner.followUps.isEmpty)
        draft.wantsAlert = false
        try draft.save(person: owner, editing: nil, now: now, in: ctx)
        let plan = try XCTUnwrap(owner.followUps.first)
        XCTAssertEqual(plan.title, "책 돌려주기")
        XCTAssertTrue(owner.matches("돌려주기"))
        XCTAssertThrowsError(try draft.save(person: other, editing: plan, now: now, in: ctx))
        XCTAssertEqual(plan.person, owner)
    }

    func testPostponeKeepsTimeAndDeleteCascades() throws {
        let container = try Storage.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        let owner = Person(name: "윤서")
        ctx.insert(owner)
        let original = FollowUpDraft.morning(after: -10, now: now, calendar: cal)
        let plan = FollowUp(title: "안부 묻기", dueAt: original, person: owner)
        ctx.insert(plan)
        try plan.postpone(days: 1, now: now, calendar: cal, in: ctx)
        let tomorrow = FollowUpDraft.morning(after: 1, now: now, calendar: cal)
        XCTAssertEqual(plan.dueAt, tomorrow)
        try plan.postpone(days: 7, now: now, calendar: cal, in: ctx)
        XCTAssertEqual(plan.dueAt, FollowUpDraft.morning(after: 8, now: now, calendar: cal))
        try plan.toggleCompletion(now: now, in: ctx)
        XCTAssertEqual(plan.completedAt, now)
        try plan.toggleCompletion(now: now, in: ctx)
        XCTAssertNil(plan.completedAt)
        ctx.delete(owner)
        try ctx.commitChanges()
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<FollowUp>()), 0)
    }

    func testRestorePreservesPlansButDoesNotOptIntoAlerts() throws {
        let source = try BackupStore(container: Storage.makeContainer(inMemory: true))
        let ctx = ModelContext(source.container)
        let person = Person(name: "민지")
        ctx.insert(person)
        let plan = FollowUp(title: "전화하기", dueAt: now, person: person)
        plan.wantsAlert = true
        ctx.insert(plan)
        let done = FollowUp(title: "꽃 선물", dueAt: now, person: person)
        done.completedAt = now
        ctx.insert(done)
        try ctx.commitChanges()
        let data = try source.export()
        let target = try BackupStore(container: Storage.makeContainer(inMemory: true))
        let preview = try target.preview(BackupArchive.decode(data))
        XCTAssertEqual(preview.followUps, 2)
        try target.restore(preview)
        let read = ModelContext(target.container)
        let items = try read.fetch(FetchDescriptor<FollowUp>())
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.first { $0.id == plan.id }?.wantsAlert, false)
        XCTAssertEqual(items.first { $0.id == done.id }?.completedAt, now)
        XCTAssertEqual(items.first?.person?.id, person.id)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var people = try XCTUnwrap(json["people"] as? [[String: Any]])
        people[0].removeValue(forKey: "followUps")
        json["people"] = people
        XCTAssertThrowsError(try BackupArchive.decode(JSONSerialization.data(withJSONObject: json)))
        json["version"] = 1
        let legacy = try BackupArchive.decode(JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(legacy.people.first?.name, "민지")
        XCTAssertNil(legacy.people.first?.followUps)
    }
}

extension FollowUpTests {
    func testAlertsIgnoreNamesAndCancelOnChanges() throws {
        let person = Person(name: "연락처")
        let task = FollowUp(title: "만나기로 한 곳", dueAt: now.addingTimeInterval(300), person: person)
        XCTAssertTrue(AlertSchedule([task]).requests.isEmpty)
        task.wantsAlert = true
        let request = try XCTUnwrap(AlertSchedule([task]).upcoming(now: now).first)
        XCTAssertFalse(request.identifier.contains(person.name))
        XCTAssertFalse(request.identifier.contains(task.title))
        let pending = [request.identifier, "unrelated"]
        task.dueAt = now.addingTimeInterval(600)
        let updated = AlertSchedule([task])
        XCTAssertEqual(updated.obsolete(in: pending, now: now), [request.identifier])
        XCTAssertTrue(updated.upcoming(now: task.dueAt).isEmpty)
        task.completedAt = now
        XCTAssertTrue(AlertSchedule([task]).requests.isEmpty)
        XCTAssertEqual(AlertSchedule([]).obsolete(in: pending, now: now), [request.identifier])
    }

    func testAlertLimitPrioritizesSoonest() {
        let person = Person(name: "가람")
        let records = (-4...72).map { offset in
            let plan = FollowUp(title: "약속", dueAt: now.addingTimeInterval(Double(offset * 60)), person: person)
            plan.wantsAlert = true
            return plan
        }
        let queued = AlertSchedule(records.reversed()).upcoming(now: now)
        XCTAssertEqual(queued.count, 60)
        XCTAssertEqual(queued.first?.date, now.addingTimeInterval(60))
        XCTAssertEqual(queued.last?.date, now.addingTimeInterval(3600))
    }
}
