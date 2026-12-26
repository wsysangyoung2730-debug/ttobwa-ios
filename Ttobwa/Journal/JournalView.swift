import SwiftData
import SwiftUI

struct JournalView: View {
    @Query(sort: \Person.updatedAt, order: .reverse) private var people: [Person]
    @State private var filter: RecordFilter = .all
    @State private var composing = false
    @State private var personEditor = false
    @State private var query = ""
    @State private var today = Date.now

    var body: some View {
        NavigationStack {
            let entries = JournalEntry.feed(people, filter: filter, query: query)
            List {
                Picker("기록 종류", selection: $filter) {
                    ForEach(RecordFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                if query.trimmed.isEmpty && filter == .all {
                    AnniversarySections(people: people, today: today)
                }
                if entries.isEmpty {
                    if !query.trimmed.isEmpty {
                        ContentUnavailableView.search(text: query)
                            .listRowBackground(Color.clear)
                    } else {
                        ContentUnavailableView {
                            Label("아직 기록이 없어요", systemImage: "book.closed")
                        } description: {
                            Text("기억하고 싶은 이야기는 메모로, 함께한 날은 추억으로 남겨 보세요.")
                        } actions: {
                            Button(people.isEmpty ? "사람 추가" : "기록 추가") { startWriting() }
                                .buttonStyle(.borderedProminent)
                        }
                        .listRowBackground(Color.clear)
                    }
                } else {
                    Section("날짜별 기록") {
                        ForEach(entries) { entry in
                            JournalLink(entry: entry)
                        }
                    }
                }
            }
            .navigationTitle("기록")
            .onAppear { today = .now }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in today = .now }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in today = .now }
            .searchable(text: $query, prompt: "사람, 장소, 기록 내용 검색")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("기록 추가", systemImage: "square.and.pencil") { startWriting() }
                }
            }
            .sheet(isPresented: $composing) {
                NewRecordView(people: people, kind: filter == .memories ? .memories : .memos)
            }
            .sheet(isPresented: $personEditor) { PersonEditor(person: nil) }
        }
    }

    private func startWriting() {
        if people.isEmpty { personEditor = true } else { composing = true }
    }
}

struct JournalLink: View {
    let entry: JournalEntry
    @State private var editing = false

    var body: some View {
        switch entry.content {
        case .meeting:
            NavigationLink {
                PersonDetailView(person: entry.person, initialTab: .timeline)
            } label: { row }
        case .memory(let event):
            NavigationLink {
                MemoryDetailView(event: event)
            } label: { row }
        case .memo(let memo):
            Button { editing = true } label: { row }
                .buttonStyle(.plain)
                .sheet(isPresented: $editing) { MemoEditor(person: entry.person, memo: memo) }
        }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                PersonAvatar(person: entry.person, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.person.name).font(.headline)
                    Text(entry.date, format: .dateTime.year().month().day())
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(entry.label).font(.caption.weight(.medium)).foregroundStyle(Color.forest)
            }
            if !entry.text.isEmpty {
                Text(entry.text).lineLimit(3)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct NewRecordView: View {
    let people: [Person]
    @State var kind: RecordFilter
    @State private var query = ""
    @State private var selection: Person?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let selection {
            if kind == .memories {
                MemoryEditor(person: selection, event: nil)
            } else {
                MemoEditor(person: selection)
            }
        } else {
            NavigationStack {
                List {
                    Picker("기록 종류", selection: $kind) {
                        Text("메모").tag(RecordFilter.memos)
                        Text("추억").tag(RecordFilter.memories)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    Section("누구에 대한 기록인가요?") {
                        let results = people.filter(RecordSearch(query).matches)
                        if results.isEmpty { Text("일치하는 사람이 없어요.").foregroundStyle(.secondary) }
                        ForEach(results) { person in
                            Button { selection = person } label: {
                                SearchPersonRow(person: person)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .searchable(text: $query, prompt: "사람 찾기")
                .navigationTitle("기록 추가")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                }
            }
        }
    }
}
