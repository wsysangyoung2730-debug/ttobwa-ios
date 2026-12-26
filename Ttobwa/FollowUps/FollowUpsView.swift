import SwiftData
import SwiftUI

struct FollowUpsView: View {
    let agenda: FollowUpAgenda
    let notice: String?
    enum Filter: Hashable { case pending, completed }
    @Binding var filter: Filter
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var people: [Person]
    @State private var adding = false
    @State private var profile: Person?
    @State private var registering = false
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section { statusPicker }

                if let notice, filter == .pending {
                    Label(notice, systemImage: "bell.badge")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if filter == .completed {
                    let finished = filtered(agenda.finished)
                    if finished.isEmpty { empty }
                    else { group(finished, title: "최근 완료순") }
                } else {
                    let sections = FollowUpAgenda.Period.allCases.map { ($0, filtered(agenda[$0])) }
                    if sections.allSatisfy({ $0.1.isEmpty }) { empty }
                    ForEach(sections, id: \.0) { period, items in
                        if !items.isEmpty { group(items, title: period.rawValue) }
                    }
                }
            }
            .listSectionSpacing(16)
            .navigationTitle("챙길 일")
            .navigationDestination(item: $profile) { person in PersonDetailView(person: person) }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "사람, 챙길 일 검색")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("챙길 일 추가", systemImage: "plus") { start() }
                        .accessibilityIdentifier("followup.add")
                }
            }
            .sheet(isPresented: $adding) { NewFollowUp() }
            .sheet(isPresented: $registering) { PersonEditor(person: nil) }
        }
    }

    @ViewBuilder private var statusPicker: some View {
        let picker = Picker("상태", selection: $filter) {
            Text("예정").tag(Filter.pending)
            Text("완료 \(agenda.finished.count)").tag(Filter.completed)
        }
        if typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
                .frame(minHeight: 44)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private var empty: some View {
        if !query.trimmed.isEmpty {
            ContentUnavailableView.search(text: query).listRowBackground(Color.clear)
        } else if filter == .completed {
            ContentUnavailableView("아직 완료한 일이 없어요", systemImage: "checkmark.circle",
                                   description: Text("예정 목록에서 동그라미를 누르면 여기에 모여요."))
                .listRowBackground(Color.clear)
        } else {
            ContentUnavailableView {
                Label(agenda.finished.isEmpty ? "다음에 꼭 챙길 일" : "다 챙겼어요", systemImage: "checklist")
            } description: {
                Text(people.isEmpty ? "사람을 먼저 등록하고 다음에 연락할 날을 정해 보세요." :
                     "빌린 책을 돌려주거나 안부를 물어볼 날을 정해 보세요. 메모를 길게 눌러 추가할 수도 있어요.")
            } actions: {
                Button(people.isEmpty ? "사람 추가" : "챙길 일 추가") { start() }
                    .buttonStyle(.borderedProminent)
            }
            .listRowBackground(Color.clear)
        }
    }

    private func group(_ items: [FollowUp], title: String) -> some View {
        Section {
            ForEach(items) { item in
                FollowUpRow(item: item, openProfile: { profile = $0 })
            }
        } header: {
            Text("\(title) · \(items.count)")
        }
    }

    private func filtered(_ items: [FollowUp]) -> [FollowUp] {
        guard !query.trimmed.isEmpty else { return items }
        let search = RecordSearch(query)
        return items.filter { search.containsAllWords(in: "\($0.person?.name ?? "") \($0.title)") }
    }

    private func start() {
        if people.isEmpty { registering = true }
        else {
            filter = .pending
            query = ""
            adding = true
        }
    }
}
