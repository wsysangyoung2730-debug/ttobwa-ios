import SwiftData
import SwiftUI

enum PeopleOrder: String, CaseIterable {
    case name = "이름순"
    case newest = "최근 등록순"
    case updated = "최근 수정순"
    case met = "첫 만남 최신순"

    func sorted(_ people: [Person], relation: Relation?, query: String) -> [Person] {
        people.filter {
            (relation == nil || $0.relation == relation) && $0.matches(query)
        }.sorted { left, right in
            switch self {
            case .newest where left.createdAt != right.createdAt:
                return left.createdAt > right.createdAt
            case .updated where left.updatedAt != right.updatedAt:
                return left.updatedAt > right.updatedAt
            case .met where left.metDate != right.metDate:
                return (left.metDate ?? .distantPast) > (right.metDate ?? .distantPast)
            default:
                let comparison = left.name.localizedStandardCompare(right.name)
                return comparison == .orderedSame
                    ? left.id.uuidString < right.id.uuidString
                    : comparison == .orderedAscending
            }
        }
    }
}

struct PeopleView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var people: [Person]
    @AppStorage("people.order") private var order: PeopleOrder = .name
    @State private var query = ""
    @State private var relation: Relation?
    @State private var editor: Editor?
    @State private var saveFailed = false

    private struct Editor: Identifiable {
        let id = UUID()
        var person: Person?
    }

    var body: some View {
        NavigationStack {
            let results = order.sorted(people, relation: relation, query: query)
            List {
                relationFilter
                if results.isEmpty {
                    emptyList
                } else {
                    rows(results.filter(\.isFavorite), title: "즐겨찾기")
                    rows(results.filter { !$0.isFavorite }, title: relation?.rawValue ?? "모든 사람")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("또봐")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "이름, 소속, 만난 곳 검색")
            .navigationDestination(for: Person.self) { person in
                PersonDetailView(person: person)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("정렬 기준", selection: $order) {
                            ForEach(PeopleOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Label("정렬", systemImage: "arrow.up.arrow.down")
                    }
                    .accessibilityValue(order.rawValue)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("사람 추가", systemImage: "plus") { editor = Editor() }
                        .accessibilityIdentifier("people.add")
                }
            }
            .sheet(item: $editor) { route in
                PersonEditor(person: route.person, initialRelation: relation ?? .acquaintance,
                             onCreate: { profile in
                    query = ""
                    if relation != nil { relation = profile.relation }
                })
            }
            .alert("즐겨찾기를 저장하지 못했어요", isPresented: $saveFailed) {
                Button("확인", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var relationFilter: some View {
        let picker = Picker("관계", selection: $relation) {
            Text("전체").tag(nil as Relation?)
            ForEach(Relation.allCases) { value in
                Text(value.rawValue).tag(Optional(value))
            }
        }
        if typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var emptyList: some View {
        if !query.trimmed.isEmpty {
            ContentUnavailableView("검색 결과가 없어요", systemImage: "magnifyingglass",
                                   description: Text("다른 이름이나 장소로 찾아보세요."))
                .listRowBackground(Color.clear)
        } else {
            ContentUnavailableView {
                Label(people.isEmpty ? "처음 만난 날부터" : "아직 등록된 사람이 없어요",
                      systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text(people.isEmpty ? "이름과 만난 장소를 남겨 두세요.\n취향과 추억은 천천히 채워 가면 돼요."
                     : "사람을 추가하거나 다른 관계를 선택해 보세요.")
            } actions: {
                Button("사람 추가") { editor = Editor() }.buttonStyle(.borderedProminent)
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
