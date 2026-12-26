import SwiftData
import SwiftUI

struct SearchView: View {
    @Query(sort: \Person.updatedAt, order: .reverse) private var people: [Person]
    @State private var query = ""
    @State private var showAllPeople = false
    @State private var showAllRecords = false

    var body: some View {
        NavigationStack {
            List {
                if query.trimmed.isEmpty {
                    suggestions
                } else {
                    let matches = people.filter(RecordSearch(query).matches)
                    let entries = JournalEntry.feed(people, query: query)
                    if matches.isEmpty && entries.isEmpty {
                        ContentUnavailableView.search(text: query).listRowBackground(Color.clear)
                    }
                    if !matches.isEmpty {
                        Section("사람 \(matches.count)명") {
                            ForEach(matches.prefix(showAllPeople ? matches.count : 5)) { person in
                                personLink(person)
                            }
                            if matches.count > 5 {
                                Button(showAllPeople ? "접기" : "사람 모두 보기") { showAllPeople.toggle() }
                            }
                        }
                    }
                    if !entries.isEmpty {
                        Section("기록 \(entries.count)개") {
                            ForEach(entries.prefix(showAllRecords ? entries.count : 10)) { entry in
                                JournalLink(entry: entry)
                            }
                            if entries.count > 10 {
                                Button(showAllRecords ? "접기" : "기록 모두 보기") { showAllRecords.toggle() }
                            }
                        }
                    }
                }
            }
            .navigationTitle("검색")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "장소, 모임, 취향, 메모, 추억 검색")
            .onChange(of: query) {
                showAllPeople = false
                showAllRecords = false
            }
        }
    }

    @ViewBuilder private var suggestions: some View {
        if people.isEmpty {
            ContentUnavailableView("기억나는 단어로 찾아보세요", systemImage: "magnifyingglass",
                                   description: Text("사람을 추가하면 이름을 몰라도 만난 곳이나 취향으로 찾을 수 있어요."))
                .listRowBackground(Color.clear)
        } else {
            let topics = suggestedTopics
            if !topics.isEmpty {
                Section {
                    ForEach(topics, id: \.self) { topic in
                        Button { query = topic } label: {
                            Label(topic, systemImage: "magnifyingglass").lineLimit(1)
                        }
                    }
                } header: {
                    Text("기억의 단서")
                }
            }
            Section {
                ForEach(people.prefix(6)) { person in personLink(person) }
            } header: {
                Text("최근 업데이트")
            } footer: {
                Text("이름 초성이나 여러 단어로 찾아보세요. ‘포항에서 만난 사람’, ‘수영을 좋아하는 친구’처럼 쓰면 프로필에서 찾아요.")
            }
        }
    }

    private var suggestedTopics: [String] {
        var topics: [String] = []
        for person in people {
            for value in [person.metPlace, person.hobbies, person.likes, person.organization] + person.circles {
                if let first = value.split(whereSeparator: { ",·\n".contains($0) }).first {
                    let tag = String(first).trimmed
                    if !tag.isEmpty && tag.count <= 20 && !topics.contains(tag) { topics.append(tag) }
                    if topics.count == 4 { return topics }
                }
            }
        }
        return topics
    }

    private func personLink(_ person: Person) -> some View {
        NavigationLink { PersonDetailView(person: person) } label: { SearchPersonRow(person: person) }
    }
}

struct SearchPersonRow: View {
    let person: Person

    var body: some View {
        HStack(spacing: 12) {
            PersonAvatar(person: person, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(person.name).font(.headline)
                Text(person.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
