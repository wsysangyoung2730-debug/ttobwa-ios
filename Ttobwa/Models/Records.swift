import Foundation
import SwiftData

@Model
final class Memo {
    @Attribute(.unique) var id: UUID
    var text: String
    var isPinned = false
    var createdAt = Date.now
    var updatedAt = Date.now
    var person: Person?

    init(text: String, person: Person) {
        self.id = UUID()
        self.text = text
        self.person = person
    }
}

@Model
final class MemoryEvent {
    @Attribute(.unique) var id: UUID
    var title: String
    var date: Date
    var place = ""
    var details = ""
    @Attribute(.externalStorage) var photo: Data?
    var createdAt = Date.now
    var updatedAt = Date.now
    var person: Person?

    init(title: String, date: Date, person: Person) {
        self.id = UUID()
        self.title = title.trimmed
        self.date = date
        self.person = person
    }
}
