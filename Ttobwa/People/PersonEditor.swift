import SwiftData
import SwiftUI

struct PersonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var loadingPhoto = false
    @State private var draft: ProfileDraft
    @State private var showDetails: Bool
    @State private var showPreferences: Bool
    @State private var showContacts: Bool
    @State private var prompt: Prompt?
    @State private var choosingContact = false
    @State private var contactNotice: String?
    @State private var phoneChoices: [String] = []
    @FocusState private var isNaming: Bool

    private let person: Person?
    private let original: ProfileDraft
    private let onCreate: (Person) -> Void
    private let onDelete: () -> Void

    private enum Prompt: String, Identifiable {
        case discard, delete, duplicate, failure
        var id: String { rawValue }
    }

    init(
        person: Person?,
        initialRelation: Relation = .acquaintance,
        initialCircle: String? = nil,
        onCreate: @escaping (Person) -> Void = { _ in },
        onDelete: @escaping () -> Void = {}
    ) {
        self.person = person
        self.onCreate = onCreate
        self.onDelete = onDelete
        var draft = ProfileDraft(person: person, initialRelation: initialRelation)
        if person == nil, let initialCircle { draft.circles = [initialCircle] }
        original = draft
        _draft = State(initialValue: draft)
        _showDetails = State(initialValue: draft.hasDetails || draft.relation != .acquaintance)
        _showPreferences = State(initialValue: draft.hasPreferences || draft.relation == .closeFriend)
        _showContacts = State(initialValue: draft.hasContacts)
    }

    var body: some View {
        NavigationStack {
            Form {
                if person == nil { importContact }
                identity
                meeting
                if person == nil {
                    Section("첫 메모") {
                        TextField("다음에 기억하고 싶은 이야기", text: $draft.quickMemo, axis: .vertical)
                            .lineLimit(2...8)
                    }
                }
                additionalInfo
                if person != nil {
                    Section {
                        Button("사람 삭제", role: .destructive) { prompt = .delete }
                    }
                }
            }
            .navigationTitle(person == nil ? "사람 추가" : "프로필 편집")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if draft == original { dismiss() } else { prompt = .discard }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { confirmSave() }
                        .disabled(!draft.canSave || loadingPhoto)
                        .accessibilityIdentifier("person.save")
                }
            }
            .alert(item: $prompt, content: alert)
            .sheet(isPresented: $choosingContact) {
                SingleContactPicker { selection in
                    choosingContact = false
                    if let selection { receive(selection) }
                }
            }
            .onChange(of: draft.relation) { _, relation in
                withAnimation {
                    showDetails = relation != .acquaintance || draft.hasDetails
                    showPreferences = relation == .closeFriend || draft.hasPreferences
                }
            }
            .onAppear { if person == nil && draft.name.isEmpty { isNaming = true } }
        }
        .interactiveDismissDisabled(draft != original)
    }

    private var importContact: some View {
        Section {
            Button("연락처에서 한 명 선택", systemImage: "person.crop.circle.badge.plus") {
                isNaming = false
                choosingContact = true
            }
            .accessibilityIdentifier("person.contact")
        } footer: {
            Text(contactNotice ?? "이름, 소속, 전화번호, 양력 생일의 빈칸만 채워요. 저장 전에 수정할 수 있어요.")
        }
    }

    private func receive(_ selection: ContactSelection) {
        phoneChoices = selection.phones
        let fields = draft.fillFromContact(selection)
        var message = fields.isEmpty ? "새로 채울 항목이 없어요." : fields.joined(separator: " · ") + " 항목을 채웠어요."
        if selection.skippedBirthday {
            message += " 양력으로 확인되지 않은 생일은 건너뛰었어요."
        }
        if !selection.phones.isEmpty {
            showContacts = true
            if selection.phones.count > 1 { message += " 연락처에서 사용할 번호를 골라 주세요." }
        }
        if selection.birthday != nil { showDetails = true }
        contactNotice = message
    }

    private var identity: some View {
        Section {
            TextField("이름 (필수)", text: $draft.name)
                .textContentType(.name)
                .focused($isNaming)
                .accessibilityIdentifier("person.name")
            Picker("관계", selection: $draft.relation) {
                ForEach(Relation.allCases) { relation in
                    Text(relation.rawValue).tag(relation)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("person.relation")
            NavigationLink {
                CirclePicker(selection: $draft.circles)
            } label: {
                LabeledContent("모임", value: draft.circles.isEmpty ? "선택" : draft.circles.joined(separator: " · "))
                    .lineLimit(2)
            }
            .accessibilityIdentifier("person.circles")
            TextField("소속", text: $draft.organization).textContentType(.organizationName)
            TextField("직업", text: $draft.occupation).textContentType(.jobTitle)
            Toggle(isOn: $draft.isFavorite) { Label("즐겨찾기", systemImage: "star") }
            PhotoField(data: $draft.photo, isPortrait: true, loading: $loadingPhoto)
        } footer: {
            if person == nil { Text("이름만 입력해도 저장할 수 있어요.") }
        }
    }

    private var endOfToday: Date {
        Calendar.current.dateInterval(of: .day, for: .now)?.end.addingTimeInterval(-1) ?? .now
    }

    private var meeting: some View {
        Section("첫 만남") {
            TextField("어디서 만났나요?", text: $draft.metPlace)
            TextField("알게 된 계기", text: $draft.metContext, axis: .vertical)
                .lineLimit(1...5)
            if let date = draft.metDate {
                DatePicker("날짜", selection: Binding(
                    get: { draft.metDate ?? date },
                    set: { draft.metDate = $0 }
                ), in: ...endOfToday, displayedComponents: .date)
                .environment(\.locale, Locale(identifier: "ko_KR"))
                Button("날짜 지우기", role: .destructive) { draft.metDate = nil }
            } else {
                Button { draft.metDate = .now } label: {
                    Label("첫 만남 날짜 추가", systemImage: "calendar.badge.plus")
                }
            }
        }
    }

    private var additionalInfo: some View {
        Section("추가 정보") {
            DisclosureGroup("생일 · MBTI · 취미", isExpanded: $showDetails) {
                BirthdayField(date: $draft.birthday)
                Picker("MBTI", selection: $draft.mbti) {
                    Text("선택 안 함").tag("")
                    ForEach(Self.types, id: \.self) { Text($0).tag($0) }
                }
                TextField("취미", text: $draft.hobbies, axis: .vertical)
            }
            DisclosureGroup("취향 · 특징", isExpanded: $showPreferences) {
                TextField("좋아하는 것", text: $draft.likes, axis: .vertical)
                TextField("싫어하는 것", text: $draft.dislikes, axis: .vertical)
                TextField("기억할 특징", text: $draft.traits, axis: .vertical)
                    .lineLimit(2...8)
            }
            DisclosureGroup("연락처", isExpanded: $showContacts) {
                TextField("전화번호", text: $draft.phone)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
                if phoneChoices.count > 1 {
                    Menu("선택한 연락처의 다른 번호 보기", systemImage: "phone.circle") {
                        ForEach(phoneChoices, id: \.self) { number in
                            Button(number) { draft.phone = number }
                        }
                    }
                }
                TextField("인스타그램 아이디 또는 프로필 주소", text: $draft.instagram)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            if draft.invalidPhone {
                Text("전화번호의 숫자와 국가번호를 확인해 주세요.").foregroundStyle(.red).font(.footnote)
            }
            if draft.invalidHandle {
                Text("인스타그램 아이디 또는 프로필 주소를 확인해 주세요.").foregroundStyle(.red).font(.footnote)
            }
        }
    }

    private static let types = [
        "ENFJ", "ENFP", "ENTJ", "ENTP", "ESFJ", "ESFP", "ESTJ", "ESTP",
        "INFJ", "INFP", "INTJ", "INTP", "ISFJ", "ISFP", "ISTJ", "ISTP"
    ]

    private func alert(_ type: Prompt) -> Alert {
        switch type {
        case .discard:
            Alert(title: Text("변경 사항을 버릴까요?"),
                  primaryButton: .destructive(Text("버리기")) { dismiss() }, secondaryButton: .cancel(Text("계속 작성")))
        case .delete:
            Alert(title: Text("\(person?.name ?? "") 님을 삭제할까요?"),
                  message: Text("이 사람의 메모, 추억, 사진, 챙길 일과 알림도 함께 삭제돼요. 되돌릴 수 없어요."),
                  primaryButton: .destructive(Text("삭제"), action: delete), secondaryButton: .cancel(Text("취소")))
        case .duplicate:
            Alert(title: Text("같은 이름이나 전화번호가 있어요"),
                  message: Text("다른 사람이라면 별도 프로필로 저장할 수 있어요."),
                  primaryButton: .default(Text("별도로 저장"), action: save), secondaryButton: .cancel(Text("취소")))
        case .failure:
            Alert(title: Text("변경 사항을 저장하지 못했어요"),
                  message: Text("저장 공간을 확인한 후 다시 시도해 주세요."), dismissButton: .default(Text("확인")))
        }
    }

    private func confirmSave() {
        guard draft.canSave else { return }
        if draft.name.trimmed != original.name || draft.phone.trimmed != original.phone {
            var request = FetchDescriptor<Person>()
            request.propertiesToFetch = [\.id, \.name, \.phone]
            do {
                let possibleDuplicate = try context.fetch(request).contains {
                    $0.id != person?.id && draft.duplicates($0)
                }
                if possibleDuplicate {
                    prompt = .duplicate
                    return
                }
            } catch {
                prompt = .failure
                return
            }
        }
        save()
    }

    private func save() {
        let profile = person ?? Person(name: draft.name.trimmed)
        if person == nil { context.insert(profile) }
        draft.apply(to: profile)
        if !draft.quickMemo.trimmed.isEmpty {
            context.insert(Memo(text: draft.quickMemo.trimmed, person: profile))
        }
        do {
            try context.commitChanges()
            if person == nil { onCreate(profile) }
            dismiss()
        } catch {
            prompt = .failure
        }
    }

    private func delete() {
        guard let person else { return }
        context.delete(person)
        do {
            try context.commitChanges()
            dismiss()
            onDelete()
        } catch {
            prompt = .failure
        }
    }
}

private struct BirthdayField: View {
    @Binding var date: Date?

    var body: some View {
        if let selected = date {
            let month = MonthDay.month(of: selected)
            let day = MonthDay.day(of: selected)
            HStack {
                Text("생일")
                Spacer()
                Picker("월", selection: Binding(
                    get: { month }, set: { date = MonthDay.date(month: $0, day: day) }
                )) {
                    ForEach(1...12, id: \.self) { Text("\($0)월").tag($0) }
                }
                .labelsHidden()
                Picker("일", selection: Binding(
                    get: { day }, set: { date = MonthDay.date(month: month, day: $0) }
                )) {
                    ForEach(1...MonthDay.lastDay(in: month), id: \.self) { Text("\($0)일").tag($0) }
                }
                .labelsHidden()
                Button {
                    date = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(minWidth: 36, minHeight: 44)
                }
                .accessibilityLabel("생일 지우기")
                .buttonStyle(.borderless)
            }
            .pickerStyle(.menu)
        } else {
            Button {
                date = MonthDay.date(month: MonthDay.month(of: .now), day: MonthDay.day(of: .now))
            } label: {
                Label("생일 추가", systemImage: "birthday.cake")
            }
        }
    }
}
