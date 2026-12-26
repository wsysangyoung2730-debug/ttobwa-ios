import SwiftData
import SwiftUI

struct JournalView: View {
    @Query(sort: \Person.updatedAt, order: .reverse) private var people: [Person]
    @State private var filter: RecordFilter = .all
    @State private var composing: NewRecord?
    @State private var personEditor = false
    @State private var query = ""
    @State private var today = Date.now
    @State private var showingCalendar = false
    @State private var selection = Date.now
    @State private var selectedProfile: Person?
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct NewRecord: Identifiable {
        let id = UUID()
        let kind: RecordFilter
        let memoryDay: Date?
    }

    var body: some View {
        NavigationStack {
            List {
                let picker = Picker("기록 종류", selection: $filter) {
                    ForEach(RecordFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                if typeSize.isAccessibilitySize {
                    picker.pickerStyle(.menu)
                } else {
                    picker.pickerStyle(.segmented)
                        .frame(minHeight: 44)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                if showingCalendar {
                    JournalCalendar(people: people, filter: filter, query: query, today: today,
                                    selection: $selection, add: startWriting, selectedProfile: $selectedProfile)
                } else {
                    feed
                }
            }
            .navigationTitle("기록")
            .navigationDestination(item: $selectedProfile) { PersonDetailView(person: $0) }
            .onAppear { today = .now }
            .onChange(of: today) { previous, current in
                if Calendar.current.isDate(selection, inSameDayAs: previous) { selection = current }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in today = .now }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in today = .now }
            .searchable(text: $query, prompt: "사람, 장소, 기록 내용 검색")
            .toolbar {
                if showingCalendar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("오늘") { selection = today }
                            .accessibilityIdentifier("calendar.today")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(showingCalendar ? "목록 보기" : "달력 보기",
                           systemImage: showingCalendar ? "list.bullet" : "calendar") {
                        showingCalendar.toggle()
                    }
                    .accessibilityIdentifier("journal.calendar")
                }
                if !showingCalendar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("기록 추가", systemImage: "square.and.pencil") { startWriting() }
                    }
                }
            }
            .sheet(item: $composing) { record in
                NewRecordView(people: people, kind: record.kind, memoryDay: record.memoryDay)
            }
            .sheet(isPresented: $personEditor) { PersonEditor(person: nil) }
        }
    }

    @ViewBuilder private var feed: some View {
        let entries = JournalEntry.feed(people, filter: filter, query: query)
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

    private func startWriting(on day: Date? = nil) {
        if people.isEmpty {
            personEditor = true
        } else {
            let kind: RecordFilter = day != nil || filter == .memories ? .memories : .memos
            composing = NewRecord(kind: kind, memoryDay: day)
        }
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
    let memoryDay: Date?
    @State private var query = ""
    @State private var selection: Person?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let selection {
            if kind == .memories {
                MemoryEditor(person: selection, event: nil, initialDate: memoryDay ?? .now)
            } else {
                MemoEditor(person: selection)
            }
        } else {
            NavigationStack {
                List {
                    if let memoryDay {
                        Label {
                            Text(memoryDay, format: .dateTime.year().month().day().weekday())
                        } icon: {
                            Image(systemName: "calendar").foregroundStyle(Color.forest)
                        }
                    } else {
                        Picker("기록 종류", selection: $kind) {
                            Text("메모").tag(RecordFilter.memos)
                            Text("추억").tag(RecordFilter.memories)
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    }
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
                .navigationTitle(memoryDay == nil ? "기록 추가" : "추억 추가")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                }
            }
        }
    }
}
