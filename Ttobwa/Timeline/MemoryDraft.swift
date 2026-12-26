import Foundation
import SwiftData

struct MemoryDraft: Equatable {
    enum SaveError: Error {
        case missingParticipant
    }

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
    var additionalPersonIDs: Set<UUID> = []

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
        guard person.modelContext === context, !person.isDeleted else { throw SaveError.missingParticipant }
        let now = Date.now
        switch source {
        case .firstMeeting:
            person.metDate = hasDate ? Self.noon(date) : nil
            person.metPlace = place.trimmed
            person.metContext = details.trimmed
        case let .memory(.some(event)):
            update(event, at: now)
        case .memory(nil):
            // 모든 참여자를 확인한 뒤 한 번만 저장한다. 각 타임라인에는 독립된 기록을 만든다.
            let recipients = try participants(including: person, in: context)
            for recipient in recipients {
                let event = MemoryEvent(title: title, date: date, person: recipient)
                context.insert(event)
                event.createdAt = now
                update(event, at: now)
                recipient.updatedAt = now
            }
        }
        person.updatedAt = now
        try context.commitChanges()
    }

    private func participants(including person: Person, in context: ModelContext) throws -> [Person] {
        let ids = Array(additionalPersonIDs.subtracting([person.id]))
        guard !ids.isEmpty else { return [person] }
        let request = FetchDescriptor<Person>(predicate: #Predicate { ids.contains($0.id) })
        let others = try context.fetch(request)
        guard others.count == ids.count, !others.contains(where: \.isDeleted) else {
            throw SaveError.missingParticipant
        }
        return [person] + others
    }

    private func update(_ event: MemoryEvent, at time: Date) {
        event.title = title.trimmed
        event.date = Self.noon(date)
        event.place = place.trimmed
        event.details = details.trimmed
        event.photo = photo
        event.updatedAt = time
    }

    private static func noon(_ date: Date) -> Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
    }
}
