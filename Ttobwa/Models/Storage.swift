import Foundation
import SwiftData

enum Storage {
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([Person.self, Memo.self, MemoryEvent.self, FollowUp.self])
        let configuration = ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: configuration)
    }
}

extension ModelContext {
    func commitChanges() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
