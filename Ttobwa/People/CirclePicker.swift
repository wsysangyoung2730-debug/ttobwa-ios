import SwiftData
import SwiftUI

struct CirclePicker: View {
    @Binding var selection: [String]
    @Query(sort: \Person.createdAt) private var people: [Person]
    @State private var input = ""

    var body: some View {
        let groups = SocialCircle.directory(people)
        let query = SocialCircle.clean(input)
        let existing = groups.first { $0.id == query.lowercased() }
        let choices = groups.filter {
            !contains($0.name) && (query.isEmpty || $0.name.localizedStandardContains(query))
        }
        List {
            Section {
                TextField("모임 검색 또는 새로 만들기", text: $input)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { add(existing?.name ?? query) }
                    .accessibilityIdentifier("circles.input")
                if !query.isEmpty {
                    if contains(query) {
                        Label("이미 선택한 모임이에요", systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    } else if existing == nil {
                        Button("‘\(query)’ 추가", systemImage: "plus.circle.fill") { add(query) }
                            .accessibilityIdentifier("circles.create")
                    }
                }
            } footer: {
                Text("여러 모임을 선택할 수 있어요. 프로필을 저장하면 반영돼요.")
            }
            if !selection.isEmpty {
                Section("선택한 모임") {
                    ForEach(selection, id: \.self) { name in
                        Button {
                            withAnimation { selection.removeAll { $0 == name } }
                        } label: {
                            HStack {
                                Label(name, systemImage: "checkmark.circle.fill")
                                Spacer()
                                Image(systemName: "xmark").font(.footnote).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel("\(name) 선택 해제")
                    }
                }
            }
            if !choices.isEmpty {
                Section("다른 모임") {
                    ForEach(choices) { group in
                        Button {
                            add(group.name)
                        } label: {
                            HStack {
                                Label(group.name, systemImage: "circle")
                                Spacer()
                                Text("\(group.count)명").font(.subheadline).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(group.name), \(group.count)명")
                        .accessibilityHint("이 모임에 추가합니다.")
                    }
                }
            }
        }
        .navigationTitle("모임 선택")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }

    private func contains(_ name: String) -> Bool {
        selection.contains { $0.lowercased() == name.lowercased() }
    }

    private func add(_ name: String) {
        guard !name.isEmpty, !contains(name) else { return }
        withAnimation {
            selection.append(name)
            input = ""
        }
    }
}

struct CircleMembersView: View {
    let name: String
    @Query private var people: [Person]
    @State private var query = ""

    var body: some View {
        let results = PeopleOrder.name.sorted(people, relation: nil, query: query, circle: .group(name.lowercased()))
        List {
            if results.isEmpty {
                ContentUnavailableView.search(text: query)
                    .listRowBackground(Color.clear)
            } else {
                Section("함께하는 사람 \(results.count)명") {
                    ForEach(results) { person in
                        NavigationLink {
                            PersonDetailView(person: person)
                        } label: {
                            SearchPersonRow(person: person)
                        }
                    }
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "이 모임에서 검색")
    }
}
