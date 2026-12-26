import SwiftData
import SwiftUI

struct NewFollowUp: View {
    var initialDay: Date? = nil
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Person.updatedAt, order: .reverse) private var people: [Person]
    @State private var person: Person?
    @State private var query = ""

    var body: some View {
        if let person {
            FollowUpEditor(person: person, initialDay: initialDay)
        } else {
            NavigationStack {
                let matches = people.filter(RecordSearch(query).matches)
                List {
                    Section("누구와 관련된 일인가요?") {
                        ForEach(matches) { profile in
                            Button { person = profile } label: { SearchPersonRow(person: profile) }
                                .buttonStyle(.plain)
                        }
                    }
                    if matches.isEmpty { ContentUnavailableView.search(text: query) }
                }
                .navigationTitle("챙길 일 추가")
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $query, prompt: "사람 찾기")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                }
            }
        }
    }
}

struct FollowUpEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @State private var draft: FollowUpDraft
    @State private var prompt: Prompt?
    @State private var saving = false
    @FocusState private var typing: Bool
    private let original: FollowUpDraft
    private let person: Person
    private let item: FollowUp?

    private enum Prompt: String, Identifiable {
        case discard, delete, past, permission, failure
        var id: String { rawValue }
    }

    init(person: Person, item: FollowUp? = nil, suggestion: String = "", initialDay: Date? = nil) {
        self.person = person
        self.item = item
        var draft = FollowUpDraft(item: item, suggestion: suggestion)
        if item == nil, let initialDay { draft.dueAt = FollowUpDraft.suggestedTime(on: initialDay) }
        original = draft
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PersonAvatar(person: person, size: 36)
                        Text(person.name).font(.headline)
                    }
                    TextField("예) 전시회 일정 물어보기", text: $draft.title, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($typing)
                        .accessibilityIdentifier("followup.title")
                }
                Section {
                    DatePicker("기한", selection: $draft.dueAt, displayedComponents: [.date, .hourAndMinute])
                    ViewThatFits(in: .horizontal) {
                        HStack { shortcuts }
                        VStack(alignment: .leading) { shortcuts }
                    }
                    .buttonStyle(.bordered)
                    .font(.subheadline)
                    if item?.completedAt == nil || draft.wantsAlert {
                        Toggle(isOn: $draft.wantsAlert) { Label("시간에 맞춰 알림", systemImage: "bell") }
                            .accessibilityIdentifier("followup.alert")
                    }
                } footer: {
                    if draft.wantsAlert && item?.completedAt == nil {
                        Text("알림에는 이름과 내용을 표시하지 않아요.")
                    }
                }
                if let item {
                    Section {
                        Button(item.completedAt == nil ? "완료하기" : "다시 챙기기",
                               systemImage: item.completedAt == nil ? "checkmark.circle" : "arrow.uturn.backward") {
                            save(toggling: true)
                        }
                        .disabled(draft.title.trimmed.isEmpty)
                        Button("챙길 일 삭제", role: .destructive) { prompt = .delete }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(item == nil ? "챙길 일 추가" : "챙길 일 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if draft == original { dismiss() } else { prompt = .discard }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
                        .disabled(draft.title.trimmed.isEmpty)
                        .accessibilityIdentifier("followup.save")
                }
            }
            .disabled(saving)
            .alert(item: $prompt, content: alert)
            .onAppear { typing = draft.title.isEmpty }
        }
        .interactiveDismissDisabled(draft != original || saving)
    }

    @ViewBuilder
    private var shortcuts: some View {
        Button("1시간 뒤") {
            let hour = Date.now.addingTimeInterval(3600)
            draft.dueAt = Calendar.current.dateInterval(of: .minute, for: hour)?.start ?? hour
        }
        Button("내일 오전") { draft.dueAt = FollowUpDraft.morning(after: 1) }
        Button("일주일 뒤") { draft.dueAt = FollowUpDraft.morning(after: 7) }
    }

    private func save(toggling: Bool = false) {
        guard !saving, !draft.title.trimmed.isEmpty else { return }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            let completing = toggling ? item?.completedAt == nil : item?.completedAt != nil
            if draft.wantsAlert && !completing {
                guard draft.dueAt > .now else { prompt = .past; return }
                let isolated = context.container.configurations.allSatisfy(\.isStoredInMemoryOnly)
                if !isolated, !(await FollowUpNotifications.authorize()) {
                    prompt = .permission
                    return
                }
            }
            do {
                try draft.save(person: person, editing: item, toggling: toggling, in: context)
                dismiss()
            } catch FollowUpDraft.Failure.past { prompt = .past }
            catch { prompt = .failure }
        }
    }

    private func alert(_ prompt: Prompt) -> Alert {
        switch prompt {
        case .discard:
            Alert(title: Text("변경 사항을 버릴까요?"),
                  primaryButton: .destructive(Text("버리기")) { dismiss() }, secondaryButton: .cancel(Text("계속 작성")))
        case .delete:
            Alert(title: Text("챙길 일을 삭제할까요?"), message: Text("예약한 알림도 취소돼요."),
                  primaryButton: .destructive(Text("삭제")) { delete() }, secondaryButton: .cancel(Text("취소")))
        case .past:
            Alert(title: Text("알림 시간을 확인해 주세요"),
                  message: Text("미래의 시각을 고르거나 알림을 꺼 주세요."), dismissButton: .default(Text("확인")))
        case .permission:
            Alert(title: Text("알림을 보낼 수 없어요"), message: Text("설정에서 알림을 허용하거나 알림을 끄고 저장해 주세요."),
                  primaryButton: .default(Text("설정 열기")) {
                      if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                  }, secondaryButton: .cancel(Text("돌아가기")))
        case .failure:
            Alert(title: Text("저장하지 못했어요"), dismissButton: .default(Text("확인")))
        }
    }

    private func delete() {
        guard let item else { return }
        context.delete(item)
        person.updatedAt = .now
        do {
            try context.commitChanges()
            dismiss()
        } catch { prompt = .failure }
    }
}
