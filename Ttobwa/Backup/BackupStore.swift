import Foundation
import SwiftData

struct BackupPreview: Sendable {
    let exportedAt: Date
    fileprivate let additions: [BackupArchive.Profile]
    let skipped: Int

    var people: Int { additions.count }
    var memos: Int { additions.reduce(0) { $0 + $1.memos.count } }
    var followUps: Int { additions.reduce(0) { $0 + ($1.followUps?.count ?? 0) } }
    var memories: Int { additions.reduce(0) { $0 + $1.memories.count } }
}

/// Each operation owns its context. Only value types move between the UI and the worker.
struct BackupStore: Sendable {
    let container: ModelContainer

    func export() throws -> Data {
        let context = ModelContext(container)
        var profiles: [BackupArchive.Profile] = []
        var bytes = 0
        func account(_ photo: Data?) throws -> Data? {
            guard let photo else { return nil }
            bytes += ((photo.count + 2) / 3) * 4 // JSON uses Base64 for Data.
            guard photo.count <= BackupArchive.maxImageBytes, bytes <= BackupArchive.maxBytes
            else { throw BackupFailure.tooLarge }
            return photo
        }

        let request = FetchDescriptor<Person>(sortBy: [SortDescriptor(\.createdAt)])
        for person in try context.fetch(request) {
            try Task.checkCancellation()
            let notes = person.memos.map {
                BackupArchive.Note(id: $0.id, text: $0.text, isPinned: $0.isPinned,
                                   createdAt: $0.createdAt, updatedAt: $0.updatedAt)
            }
            let events = try person.memories.map {
                BackupArchive.Event(id: $0.id, title: $0.title, date: $0.date, place: $0.place,
                                    details: $0.details, photo: try account($0.photo),
                                    createdAt: $0.createdAt, updatedAt: $0.updatedAt)
            }
            let plans = person.followUps.map {
                BackupArchive.Plan(id: $0.id, title: $0.title, dueAt: $0.dueAt, completedAt: $0.completedAt)
            }
            profiles.append(BackupArchive.Profile(
                id: person.id, name: person.name, relation: person.relation.rawValue,
                isFavorite: person.isFavorite, circles: person.circles.isEmpty ? nil : person.circles,
                photo: try account(person.photo),
                organization: person.organization, occupation: person.occupation,
                metPlace: person.metPlace, metContext: person.metContext,
                metDate: person.metDate, birthday: person.birthday,
                mbti: person.mbti, likes: person.likes, dislikes: person.dislikes,
                hobbies: person.hobbies, traits: person.traits, instagram: person.instagram, phone: person.phone,
                createdAt: person.createdAt, updatedAt: person.updatedAt, memos: notes, memories: events,
                followUps: plans
            ))
        }

        return try BackupArchive(format: BackupArchive.signature, version: BackupArchive.currentVersion,
                                 exportedAt: .now, people: profiles).encoded()
    }

    func preview(_ archive: BackupArchive) throws -> BackupPreview {
        let context = ModelContext(container)
        let existing = try personIDs(in: context)
        let additions = archive.people.filter { !existing.contains($0.id) }
        try checkChildren(additions, in: context)
        return BackupPreview(exportedAt: archive.exportedAt, additions: additions,
                             skipped: archive.people.count - additions.count)
    }

    func restore(_ preview: BackupPreview) throws {
        guard !preview.additions.isEmpty else { return }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        // SwiftData treats duplicate unique IDs as updates. Check again after confirmation.
        let existing = try personIDs(in: context)
        guard !preview.additions.contains(where: { existing.contains($0.id) })
        else { throw BackupFailure.changed }
        try checkChildren(preview.additions, in: context)
        do {
            for profile in preview.additions {
                try Task.checkCancellation()
                try profile.insert(in: context)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func personIDs(in context: ModelContext) throws -> Set<UUID> {
        var request = FetchDescriptor<Person>()
        request.propertiesToFetch = [\.id]
        return Set(try context.fetch(request).map(\.id))
    }

    private func checkChildren(_ additions: [BackupArchive.Profile], in context: ModelContext) throws {
        var plans = FetchDescriptor<FollowUp>()
        plans.propertiesToFetch = [\.id]
        let planIDs = Set(try context.fetch(plans).map(\.id))
        var notes = FetchDescriptor<Memo>()
        var events = FetchDescriptor<MemoryEvent>()
        notes.propertiesToFetch = [\.id]
        events.propertiesToFetch = [\.id]
        let memoIDs = Set(try context.fetch(notes).map(\.id))
        let eventIDs = Set(try context.fetch(events).map(\.id))
        for profile in additions {
            guard !(profile.followUps ?? []).contains(where: { planIDs.contains($0.id) }),
                  !profile.memos.contains(where: { memoIDs.contains($0.id) }),
                  !profile.memories.contains(where: { eventIDs.contains($0.id) })
            else { throw BackupFailure.conflict }
        }
    }
}

private extension BackupArchive.Profile {
    func insert(in context: ModelContext) throws {
        guard let kind = Relation(rawValue: relation) else { throw BackupFailure.damaged }
        let person = Person(name: name)
        person.id = id
        person.relation = kind
        person.isFavorite = isFavorite
        person.circles = circles ?? []
        person.photo = photo
        person.organization = organization
        person.occupation = occupation
        person.metPlace = metPlace
        person.metContext = metContext
        person.metDate = metDate
        person.birthday = birthday
        person.mbti = mbti
        person.likes = likes
        person.dislikes = dislikes
        person.hobbies = hobbies
        person.traits = traits
        person.instagram = instagram
        person.phone = phone
        person.createdAt = createdAt
        person.updatedAt = updatedAt
        context.insert(person)

        // 다른 기기에서 복원해도 알림은 사용자가 다시 켤 때만 예약한다.
        for raw in followUps ?? [] {
            let plan = FollowUp(title: raw.title, dueAt: raw.dueAt, person: person)
            plan.id = raw.id
            plan.completedAt = raw.completedAt
            context.insert(plan)
        }
        for raw in memos {
            let memo = Memo(text: raw.text, person: person)
            memo.id = raw.id
            memo.isPinned = raw.isPinned
            memo.createdAt = raw.createdAt
            memo.updatedAt = raw.updatedAt
            context.insert(memo)
        }
        for raw in memories {
            let event = MemoryEvent(title: raw.title, date: raw.date, person: person)
            event.id = raw.id
            event.place = raw.place
            event.details = raw.details
            event.photo = raw.photo
            event.createdAt = raw.createdAt
            event.updatedAt = raw.updatedAt
            context.insert(event)
        }
    }
}
