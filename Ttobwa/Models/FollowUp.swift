import Foundation
import SwiftData

@Model
final class FollowUp {
    @Attribute(.unique) var id: UUID
    var title: String
    var dueAt: Date
    var completedAt: Date?
    var wantsAlert = false
    var person: Person?

    init(title: String, dueAt: Date, person: Person) {
        self.id = UUID()
        self.title = title.trimmed
        self.dueAt = dueAt
        self.person = person
    }

    func toggleCompletion(now: Date = .now, in context: ModelContext) throws {
        completedAt = completedAt == nil ? now : nil
        person?.updatedAt = now
        try context.commitChanges()
    }

    func postpone(days: Int, now: Date = .now, calendar: Calendar = .current, in context: ModelContext) throws {
        guard completedAt == nil, days > 0 else { return }
        let time = calendar.dateComponents([.hour, .minute], from: dueAt)
        // 지난 일도 한 번에 미래로 미룬다. 시간은 사용자가 골랐던 시각을 유지한다.
        guard let day = calendar.date(byAdding: .day, value: days, to: max(dueAt, now)),
              let newDate = calendar.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0,
                                          second: 0, of: day) else { return }
        dueAt = newDate
        person?.updatedAt = now
        try context.commitChanges()
    }

    static func upcoming(_ items: [FollowUp]) -> [FollowUp] {
        items.filter { $0.completedAt == nil }.sorted {
            if $0.dueAt != $1.dueAt { return $0.dueAt < $1.dueAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
}

struct FollowUpDraft: Equatable {
    var title: String
    var dueAt: Date
    var wantsAlert: Bool

    init(item: FollowUp? = nil, suggestion: String = "", now: Date = .now, calendar: Calendar = .current) {
        title = item?.title ?? suggestion.trimmed
        dueAt = item?.dueAt ?? Self.morning(after: 1, now: now, calendar: calendar)
        wantsAlert = item?.wantsAlert ?? false
    }

    static func morning(after days: Int, now: Date = .now, calendar: Calendar = .current) -> Date {
        let day = calendar.date(byAdding: .day, value: days, to: now) ?? now
        return calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) ?? day
    }

    static func suggestedTime(on date: Date, now: Date = .now, calendar: Calendar = .current) -> Date {
        let ten = morning(after: 0, now: date, calendar: calendar)
        guard calendar.isDate(date, inSameDayAs: now), ten <= now,
              let end = calendar.dateInterval(of: .day, for: date)?.end else { return ten }
        let next = calendar.dateInterval(of: .hour, for: now)?.end ?? now
        return min(next, end.addingTimeInterval(-60))
    }

    enum Failure: Error { case invalid, past }

    func save(person: Person, editing item: FollowUp?, toggling: Bool = false,
              now: Date = .now, in context: ModelContext) throws {
        guard !title.trimmed.isEmpty, person.modelContext === context,
              item == nil || (item?.person?.id == person.id && item?.modelContext === context)
        else { throw Failure.invalid }
        let completed = toggling ? (item?.completedAt == nil ? now : nil) : item?.completedAt
        if wantsAlert && dueAt <= now && completed == nil { throw Failure.past }
        let record = item ?? FollowUp(title: title, dueAt: dueAt, person: person)
        if item == nil { context.insert(record) }
        record.title = title.trimmed
        record.dueAt = dueAt
        record.wantsAlert = wantsAlert
        record.completedAt = completed
        person.updatedAt = now
        try context.commitChanges()
    }
}

struct FollowUpAgenda {
    enum Period: String, CaseIterable, Identifiable {
        case late = "기한 지남"
        case today = "오늘"
        case soon = "앞으로 7일"
        case later = "그 이후"
        var id: Self { self }
    }

    private var groups: [Period: [FollowUp]] = [:]
    let finished: [FollowUp]
    var badge: Int { self[.late].count + self[.today].count }
    var isEmpty: Bool { groups.isEmpty }

    subscript(period: Period) -> [FollowUp] { groups[period] ?? [] }

    init(_ items: [FollowUp], now: Date = .now, calendar: Calendar = .current) {
        finished = items.filter { $0.completedAt != nil }.sorted {
            ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast)
        }
        let end = calendar.date(byAdding: .day, value: 8, to: calendar.startOfDay(for: now)) ?? now
        for item in FollowUp.upcoming(items) {
            let period: Period
            if item.dueAt < now { period = .late }
            else if calendar.isDate(item.dueAt, inSameDayAs: now) { period = .today }
            else if item.dueAt < end { period = .soon }
            else { period = .later }
            groups[period, default: []].append(item)
        }
    }
}
