import Foundation
import SwiftData

struct MemoryDraft: Equatable {
    enum Source: Equatable {
        case firstMeeting
        case memory(MemoryEvent?)
    }

    let source: Source
    var title = ""
    var date: Date
    var hasDate = true
    var place: String
    var details: String
    var photo: Data?

    init(person: Person, source: Source, initialDate: Date = .now) {
        self.source = source
        switch source {
        case .firstMeeting:
            date = Self.noon(person.metDate ?? .now)
            hasDate = person.metDate != nil
            place = person.metPlace
            details = person.metContext
        case let .memory(event):
            title = event?.title ?? ""
            date = Self.noon(event?.date ?? initialDate)
            place = event?.place ?? ""
            details = event?.details ?? ""
            photo = event?.photo
        }
    }

    var canSave: Bool { source == .firstMeeting || !title.trimmed.isEmpty }

    func save(for person: Person, in context: ModelContext) throws {
        guard canSave else { return }
        let now = Date.now
        let day = Self.noon(date)
        switch source {
        case .firstMeeting:
            person.metDate = hasDate ? day : nil
            person.metPlace = place.trimmed
            person.metContext = details.trimmed
        case let .memory(existing):
            let event = existing ?? MemoryEvent(title: title, date: day, person: person)
            if existing == nil { context.insert(event) }
            event.title = title.trimmed
            event.date = day
            event.place = place.trimmed
            event.details = details.trimmed
            event.photo = photo
            event.updatedAt = now
        }
        person.updatedAt = now
        try context.commitChanges()
    }

    private static func noon(_ date: Date) -> Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
    }
}
