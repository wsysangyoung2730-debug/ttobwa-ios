import SwiftData
import SwiftUI

struct MemoryParticipants: View {
    let primary: Person
    @Binding var selection: Set<UUID>
    @Query(sort: \Person.name) private var people: [Person]
    @State private var choosing = false

    var body: some View {
        let candidates = people.filter { $0.id != primary.id }
        if !candidates.isEmpty || !selection.isEmpty {
            Button {
                choosing = true
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("함께한 사람", systemImage: "person.2")
                        if !selection.isEmpty {
                            let names = candidates.filter { selection.contains($0.id) }.map(\.name)
                            Text(([primary.name] + names).joined(separator: ", "))
                                .font(.subheadline).foregroundStyle(.secondary)
                                .lineLimit(2).multilineTextAlignment(.leading)
                        }
                    }
                    Spacer()
                    if !selection.isEmpty {
                        Text("\(selection.count + 1)명").foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("memory.participants")
            .sheet(isPresented: $choosing) {
                ParticipantPicker(primary: primary, candidates: candidates, initial: selection) { selection = $0 }
            }
        }
    }
}

private struct ParticipantPicker: View {
    let primary: Person
    let candidates: [Person]
    let apply: (Set<UUID>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID>
    @State private var circle = CircleFilter.all
    @State private var query = ""
    @State private var selectedOnly = false

    init(primary: Person, candidates: [Person], initial: Set<UUID>, apply: @escaping (Set<UUID>) -> Void) {
        self.primary = primary
        self.candidates = candidates
        self.apply = apply
        _selected = State(initialValue: initial.intersection(candidates.map(\.id)))
    }

    var body: some View {
        NavigationStack {
            let groups = SocialCircle.directory(candidates)
            let matches = PeopleOrder.name.sorted(candidates, relation: nil, query: query, circle: circle)
            let visible = selectedOnly ? matches.filter { selected.contains($0.id) } : matches
            List {
                Section {
                    HStack {
                        SearchPersonRow(person: primary)
                        Text("기본").font(.subheadline).foregroundStyle(.secondary)
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.forest)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue("항상 포함")
                } footer: {
                    Text("상대에게 전송되지 않아요. 추억과 사진은 이 기기의 각 타임라인에 저장되며, 나중에 따로 편집할 수 있어요.")
                }
                if !groups.isEmpty {
                    CircleFilterBar(groups: groups, hasUnassigned: candidates.contains { $0.circles.isEmpty },
                                    selection: $circle)
                }
                Section {
                    if candidates.count > 8 {
                        Toggle("선택한 사람만 보기", isOn: $selectedOnly)
                    }
                    if case .group = circle, !selectedOnly, matches.count > 1 {
                        let ids = Set(matches.map(\.id))
                        let complete = ids.isSubset(of: selected)
                        Button(complete ? "표시된 \(ids.count)명 선택 해제" : "표시된 \(ids.count)명 모두 선택") {
                            if complete { selected.subtract(ids) } else { selected.formUnion(ids) }
                        }
                    }
                    if visible.isEmpty {
                        Text(selectedOnly ? "현재 목록에 선택한 사람이 없어요." : "일치하는 사람이 없어요.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(visible) { person in
                        participantRow(person)
                    }
                } header: {
                    Text("기본 포함 \(selected.count + 1)명 선택")
                }
            }
            .navigationTitle("함께한 사람")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "이름, 모임, 소속으로 찾기")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") {
                        apply(selected)
                        dismiss()
                    }
                    .accessibilityIdentifier("memory.participants.done")
                }
            }
        }
    }

    private func participantRow(_ person: Person) -> some View {
        let included = selected.contains(person.id)
        return Button {
            if included { selected.remove(person.id) } else { selected.insert(person.id) }
        } label: {
            HStack {
                SearchPersonRow(person: person)
                Image(systemName: included ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(included ? Color.forest : .secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(person.name), \(person.subtitle)")
        .accessibilityAddTraits(included ? .isSelected : [])
        .accessibilityIdentifier("memory.participant.\(person.id.uuidString)")
    }
}
