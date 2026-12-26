import Foundation
import SwiftData

enum Relation: String, CaseIterable, Identifiable {
    case acquaintance = "지인"
    case friend = "친구"
    case closeFriend = "친한 친구"

    var id: Self { self }
}

@Model
final class Person {
    @Attribute(.unique) var id: UUID
    var name: String
    private var relationValue: String = "지인"
    var isFavorite = false
    @Attribute(.externalStorage) var photo: Data?
    var organization = ""
    var occupation = ""
    var metPlace = ""
    var metContext = ""
    var metDate: Date?
    var birthday: Date?
    var mbti = ""
    var likes = ""
    var dislikes = ""
    var hobbies = ""
    var traits = ""
    var instagram = ""
    var phone = ""
    var createdAt = Date.now
    var updatedAt = Date.now

    @Relationship(deleteRule: .cascade, inverse: \Memo.person)
    var memos: [Memo] = []
    @Relationship(deleteRule: .cascade, inverse: \MemoryEvent.person)
    var memories: [MemoryEvent] = []

    init(name: String) {
        self.id = UUID()
        self.name = name.trimmed
    }

    var relation: Relation {
        get { Relation(rawValue: relationValue) ?? .acquaintance }
        set { relationValue = newValue.rawValue }
    }

    var subtitle: String {
        [organization, metPlace, occupation, metContext].first { !$0.isEmpty } ?? relation.rawValue
    }

    func matches(_ query: String) -> Bool {
        RecordSearch(query).matches(self)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
