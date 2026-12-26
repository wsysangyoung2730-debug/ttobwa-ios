import SwiftData
import SwiftUI

struct PeopleView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var people: [Person]
    @AppStorage("people.order") private var order: PeopleOrder = .name
    @State private var query = ""
    @State private var filter = RelationFilter.all
    @State private var circle = CircleFilter.all
    @State private var editor: Editor?
    @State private var saveFailed = false
    @State private var settings = false

    private enum RelationFilter: Hashable {
        case all
        case only(Relation)

        var relation: Relation? {
            switch self {
            case .all: nil
            case .only(let relation): relation
            }
        }
    }

    private struct Editor: Identifiable {
        let id = UUID()
        var person: Person?
    }

    var body: some View {
        NavigationStack {
            let groups = SocialCircle.directory(people)
            let hasUnassigned = people.contains { $0.circles.isEmpty }
            let results = order.sorted(people, relation: filter.relation, query: query, circle: circle)
            List {
                Section {
                    relationFilter
                    if !groups.isEmpty {
                        CircleFilterBar(groups: groups, hasUnassigned: hasUnassigned, selection: $circle)
                    }
                }
                if results.isEmpty {
                    emptyList
                } else {
                    rows(results.filter(\.isFavorite), title: "즐겨찾기")
                    rows(results.filter { !$0.isFavorite }, title: filter.relation?.rawValue ?? "모든 사람")
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(16)
            .onChange(of: groups) { _, updated in
                if case .group = circle, circle.selectedName(in: updated) == nil { circle = .all }
                if updated.isEmpty { circle = .all }
            }
            .onChange(of: hasUnassigned) { _, available in
                if !available && circle == .unassigned { circle = .all }
            }
            .navigationTitle("또봐")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "이름, 모임, 소속, 만난 곳 검색")
            .navigationDestination(for: Person.self) { person in
                PersonDetailView(person: person)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("설정", systemImage: "gearshape") { settings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("정렬 기준", selection: $order) {
                            ForEach(PeopleOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Label("정렬", systemImage: "arrow.up.arrow.down")
                    }
                    .accessibilityValue(order.rawValue)
                    .accessibilityIdentifier("people.sort")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("사람 추가", systemImage: "plus") { editor = Editor() }
                        .accessibilityIdentifier("people.add")
                }
            }
            .sheet(isPresented: $settings) { SettingsView() }
            .sheet(item: $editor) { route in
                PersonEditor(person: route.person, initialRelation: filter.relation ?? .acquaintance,
                             initialCircle: circle.selectedName(in: groups),
                             onCreate: { profile in
                    query = ""
                    if filter != .all { filter = .only(profile.relation) }
                    if !circle.matches(profile) { circle = .all }
                })
            }
            .alert("즐겨찾기를 저장하지 못했어요", isPresented: $saveFailed) {
                Button("확인", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var relationFilter: some View {
        let picker = Picker("관계", selection: $filter) {
            Text("전체").tag(RelationFilter.all)
            ForEach(Relation.allCases) { value in
                Text(value.rawValue).tag(RelationFilter.only(value))
            }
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

    private var emptyAddIdentifier: String {
        #if DEBUG
        // 앱이 실제로 메모리 저장소만 사용하는 경우에만 UI 테스트에 진입을 허용한다.
        let stores = context.container.configurations
        if ProcessInfo.processInfo.arguments.contains("-uitesting"),
           people.isEmpty, !stores.isEmpty, stores.allSatisfy(\.isStoredInMemoryOnly) {
            return "uitest.ready"
        }
        #endif
        return "people.empty.add"
    }

    @ViewBuilder
    private var emptyList: some View {
        if !query.trimmed.isEmpty {
            ContentUnavailableView("검색 결과가 없어요", systemImage: "magnifyingglass",
                                   description: Text("다른 이름이나 장소로 찾아보세요."))
                .listRowBackground(Color.clear)
        } else if circle != .all {
            ContentUnavailableView {
                Label("해당하는 사람이 없어요", systemImage: "person.3")
            } description: {
                Text("다른 관계를 선택하거나 모임 필터를 해제해 보세요.")
            } actions: {
                Button("모임 전체 보기") { circle = .all }
            }
            .listRowBackground(Color.clear)
        } else {
            ContentUnavailableView {
                Label(people.isEmpty ? "첫 사람을 등록해 보세요" : "아직 등록된 사람이 없어요",
                      systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text(people.isEmpty ? "이름만 적어도 돼요.\n취향과 추억은 나중에 더할 수 있어요."
                     : "사람을 추가하거나 다른 관계를 선택해 보세요.")
            } actions: {
                Button("사람 추가") { editor = Editor() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier(emptyAddIdentifier)
            }
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private func rows(_ entries: [Person], title: String) -> some View {
        if !entries.isEmpty {
            Section(title) {
                ForEach(entries) { person in
                    NavigationLink(value: person) {
                        HStack(spacing: 12) {
                            PersonAvatar(person: person, size: 48)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(person.name).font(.headline)
                                Text(person.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                            }
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                    .swipeActions(edge: .leading) {
                        favoriteAction(person).tint(.orange)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        editAction(person).tint(.forest)
                    }
                    .contextMenu {
                        favoriteAction(person)
                        editAction(person)
                    }
                }
            }
        }
    }

    private func favoriteAction(_ person: Person) -> some View {
        Button(person.isFavorite ? "즐겨찾기 해제" : "즐겨찾기 추가",
               systemImage: person.isFavorite ? "star.slash" : "star") {
            person.isFavorite.toggle()
            person.updatedAt = .now
            do { try context.commitChanges() } catch { saveFailed = true }
        }
    }

    private func editAction(_ person: Person) -> some View {
        Button("편집", systemImage: "pencil") { editor = Editor(person: person) }
    }
}
