import SwiftUI

struct PersonDetailView: View {
    let person: Person
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false

    var body: some View {
        List {
            if person.modelContext != nil {
                header
                ProfileSections(person: person)
            }
        }
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("편집", systemImage: "square.and.pencil") { editing = true }
                    .labelStyle(.titleAndIcon)
                    .accessibilityIdentifier("person.edit")
            }
        }
        .sheet(isPresented: $editing) {
            PersonEditor(person: person, onDelete: { dismiss() })
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            PersonAvatar(person: person, size: 96)
            Text(person.name).font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text([person.relation.rawValue, person.occupation].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 0, trailing: 8))
    }
}
