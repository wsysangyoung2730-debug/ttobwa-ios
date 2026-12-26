import Foundation
import SwiftData

extension MemoProfile {
    init(person: Person) {
        values = [
            .mbti: person.mbti, .likes: person.likes,
            .dislikes: person.dislikes, .hobbies: person.hobbies,
            .organization: person.organization, .occupation: person.occupation,
            .instagram: person.instagram, .phone: person.phone
        ]
    }
}

/// 메모 원문과 사용자가 선택한 프로필 변경을 같은 컨텍스트에서 한 번에 저장한다.
enum MemoStore {
    enum ValidationError: Error { case empty, invalidOwner }

    static func save(
        text: String, pinned: Bool, profile: MemoProfile?,
        memo: Memo?, person: Person, in context: ModelContext
    ) throws {
        guard !text.trimmed.isEmpty else { throw ValidationError.empty }
        if let memo {
            guard memo.person?.id == person.id else { throw ValidationError.invalidOwner }
            if memo.text != text {
                memo.text = text
                memo.updatedAt = .now
            }
            memo.isPinned = pinned
        } else {
            let record = Memo(text: text, person: person)
            record.isPinned = pinned
            context.insert(record)
        }
        if let values = profile?.values {
            if let mbti = values[.mbti] { person.mbti = mbti }
            if let likes = values[.likes] { person.likes = likes }
            if let dislikes = values[.dislikes] { person.dislikes = dislikes }
            if let hobbies = values[.hobbies] { person.hobbies = hobbies }
            if let organization = values[.organization] { person.organization = organization }
            if let occupation = values[.occupation] { person.occupation = occupation }
            if let instagram = values[.instagram] { person.instagram = instagram }
            if let phone = values[.phone] { person.phone = phone }
        }
        person.updatedAt = .now
        try context.commitChanges()
    }
}
