import SwiftUI

enum DetailTab: String, CaseIterable {
    case profile = "프로필"
    case memos = "메모"
    case timeline = "타임라인"
}

struct PersonDetailView: View {
    let person: Person
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var tab: DetailTab
    @State private var editing = false
    @State private var adding = false

    init(person: Person, initialTab: DetailTab = .profile) {
        self.person = person
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        List {
            if person.modelContext != nil {
                header
                switch tab {
                case .profile:
                    ProfileSections(person: person)
                    ProfileFollowUps(person: person)
                case .memos: MemoSections(person: person)
                case .timeline: TimelineSections(person: person)
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 6, for: .scrollContent)
        .listSectionSpacing(20)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("편집", systemImage: "square.and.pencil") { editing = true }
                    .labelStyle(.titleAndIcon)
                    .accessibilityIdentifier("person.edit")
            }
            if tab != .profile {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tab == .memos ? "메모 추가" : "추억 추가", systemImage: "plus") { adding = true }
                        .accessibilityIdentifier("detail.add")
                }
            }
        }
        .sheet(isPresented: $editing) {
            PersonEditor(person: person, onDelete: { dismiss() })
        }
        .sheet(isPresented: $adding) {
            if tab == .timeline {
                MemoryEditor(person: person, event: nil)
            } else {
                MemoEditor(person: person)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            PersonAvatar(person: person, size: 88)
            Text(person.name).font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text([person.relation.rawValue, person.occupation].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            let picker = Picker("사람 상세", selection: $tab) {
                ForEach(DetailTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if typeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented).padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0))
    }
}
