import SwiftData
import SwiftUI

struct MemoEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isWriting: Bool

    let person: Person
    let memo: Memo?

    @State private var text: String
    @State private var pinned: Bool
    @State private var suggestions: [MemoSuggestion] = []
    @State private var selected: Set<MemoSuggestion> = []
    @State private var conflicts: [String] = []
    @State private var showConflicts = false
    @State private var showDiscard = false
    @State private var showError = false

    init(person: Person, memo: Memo? = nil) {
        self.person = person
        self.memo = memo
        _text = State(initialValue: memo?.text ?? "")
        _pinned = State(initialValue: memo?.isPinned ?? false)
    }

    private var hasChanges: Bool {
        text != (memo?.text ?? "") || pinned != (memo?.isPinned ?? false) || !selected.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("예: 고양이를 좋아하고 요즘 수영을 배우고 있어요.", text: $text, axis: .vertical)
                        .lineLimit(5...15)
                        .focused($isWriting)
                        .accessibilityLabel("메모 내용")
                        .accessibilityIdentifier("memo.text")
                    Toggle(isOn: $pinned) {
                        Label("상단에 고정", systemImage: pinned ? "pin.fill" : "pin")
                    }
                } header: {
                    Text(person.name)
                } footer: {
                    if let memo {
                        Text("작성일 \(memo.createdAt.formatted(date: .long, time: .shortened))")
                    }
                }

                profileChoices
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(memo == nil ? "새 메모" : "메모 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if hasChanges { showDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
                        .disabled(text.trimmed.isEmpty || !hasChanges)
                        .accessibilityIdentifier("memo.save")
                }
            }
            .onAppear { isWriting = memo == nil }
            .task(id: text) { await updateSuggestions(for: text) }
            .alert("기존 프로필을 변경할까요?", isPresented: $showConflicts) {
                Button("변경하고 저장") { save(confirmed: true) }
                Button("메모만 저장") { persist(profile: nil) }
                Button("취소", role: .cancel) {}
            } message: {
                Text(conflicts.joined(separator: "\n"))
            }
            .confirmationDialog("작성한 내용을 버릴까요?", isPresented: $showDiscard, titleVisibility: .visible) {
                Button("변경 사항 버리기", role: .destructive) { dismiss() }
                Button("계속 작성", role: .cancel) {}
            }
            .alert("메모를 저장하지 못했어요", isPresented: $showError) {
                Button("확인", role: .cancel) {}
            } message: {
                Text("저장 공간을 확인하고 다시 시도해 주세요.")
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    @ViewBuilder
    private var profileChoices: some View {
        if suggestions.isEmpty {
            Section {
                Label("MBTI나 좋아하는 것을 적으면 프로필에 추가할 항목을 제안해요.", systemImage: "lightbulb")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            Section {
                ForEach(suggestions, id: \.self) { candidate in
                    Toggle(isOn: selection(for: candidate)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(candidate.field.rawValue)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(candidate.value)
                        }
                    }
                }
            } header: {
                Text("프로필에도 저장")
            } footer: {
                Text("기기에서 문장 일부를 찾아 제안해요. 선택한 항목만 프로필에 반영하고 원문은 그대로 저장해요.")
            }
        }
    }

    private func selection(for candidate: MemoSuggestion) -> Binding<Bool> {
        Binding {
            selected.contains(candidate)
        } set: { isOn in
            if isOn { selected.insert(candidate) } else { selected.remove(candidate) }
        }
    }

    @MainActor
    private func updateSuggestions(for draft: String) async {
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let parsed = await Task.detached(priority: .userInitiated) {
            MemoParser.suggestions(in: draft)
        }.value
        guard !Task.isCancelled, text == draft else { return }
        let profile = MemoProfile(person: person)
        suggestions = parsed.filter { !profile.contains($0) }
        selected.formIntersection(suggestions)
    }

    private func save(confirmed: Bool = false) {
        guard !selected.isEmpty else { return persist(profile: nil) }
        // 마지막 키 입력 직후 저장해도 이미 사라진 후보가 반영되지 않도록 확인한다.
        let choices = MemoParser.suggestions(in: text).filter { selected.contains($0) }
        let changes = MemoProfile(person: person).applying(choices)
        if !changes.conflicts.isEmpty && (!confirmed || changes.conflicts != conflicts) {
            conflicts = changes.conflicts
            showConflicts = true
        } else {
            persist(profile: changes.profile)
        }
    }

    private func persist(profile: MemoProfile?) {
        do {
            try MemoStore.save(
                text: text, pinned: pinned, profile: profile,
                memo: memo, person: person, in: context
            )
            dismiss()
        } catch {
            showError = true
        }
    }
}
