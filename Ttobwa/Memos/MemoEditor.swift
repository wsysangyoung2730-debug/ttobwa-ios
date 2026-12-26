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
    @State private var review = MemoReview()
    @State private var analyzedText: String?
    @State private var correcting: MemoSuggestion?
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
        text != (memo?.text ?? "") || pinned != (memo?.isPinned ?? false) || !review.selected.isEmpty
    }

    private var canSave: Bool {
        guard hasChanges, !text.trimmed.isEmpty else { return false }
        // 원문을 수정하는 동안에는 이전 문장의 선택을 프로필에 반영하지 않는다.
        return review.selected.isEmpty || (analyzedText == text && !review.hasContradiction)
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
                        .disabled(!canSave)
                        .accessibilityIdentifier("memo.save")
                }
            }
            .sheet(item: $correcting) { candidate in
                MemoCorrection(source: candidate, current: review.value(for: candidate)) { value in
                    review.select(value, for: candidate)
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
        if review.suggestions.isEmpty {
            Section {
                Label("‘딸기랑 수박을 좋아해’처럼 취향을 적어 보세요. ‘소속: 독서 모임’, ‘인스타: @mira’처럼 한 줄씩 적어도 돼요.",
                      systemImage: "lightbulb")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            Section {
                if review.hasContradiction {
                    Label("같은 항목을 ‘좋아해요’와 ‘싫어해요’에 모두 선택했어요. 한쪽만 남겨 주세요.",
                          systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
                ForEach(review.suggestions) { candidate in
                    suggestionRow(candidate)
                        .disabled(analyzedText != text)
                }
            } header: {
                Text("프로필에도 저장 · \(review.selected.count)개 선택")
            } footer: {
                Text("연필을 눌러 항목을 고칠 수 있어요. 선택한 항목만 프로필에 반영하고 메모 원문은 그대로 저장해요.")
            }
        }
    }

    private func suggestionRow(_ candidate: MemoSuggestion) -> some View {
        let value = review.value(for: candidate)
        let selection = Binding {
            review.selected.contains(candidate)
        } set: { active in
            review.setSelected(active, for: candidate)
        }
        return HStack(spacing: 8) {
            Button {
                isWriting = false
                correcting = candidate
            } label: {
                Image(systemName: "pencil.circle")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(candidate.field.rawValue) \(value.value) 수정")
            .accessibilityIdentifier("memo.edit.\(candidate.field)")
            Toggle(isOn: selection) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.field.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value.value).fixedSize(horizontal: false, vertical: true)
                    if value != candidate {
                        Text("수정 전  \(candidate.value)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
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
        review.update(parsed.filter { !profile.contains($0) })
        analyzedText = draft
    }

    private func save(confirmed: Bool = false) {
        guard canSave else { return }
        guard !review.selected.isEmpty else { return persist(profile: nil) }
        let changes = MemoProfile(person: person).applying(review.choices)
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

private struct MemoCorrection: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var input: String
    private let source: MemoSuggestion
    private let select: (MemoSuggestion) -> Void

    init(source: MemoSuggestion, current: MemoSuggestion, select: @escaping (MemoSuggestion) -> Void) {
        self.source = source
        self.select = select
        _input = State(initialValue: current.value)
    }

    private var validated: MemoSuggestion? { source.field.validated(input) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(source.field.rawValue, text: $input)
                        .focused($focused)
                        .textInputAutocapitalization(source.field == .mbti ? .characters : .never)
                        .keyboardType(keyboard)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("memo.correction")
                    if input != source.value {
                        Button("원래 제안으로 되돌리기") { input = source.value }
                    }
                } header: {
                    Text(source.field.rawValue)
                } footer: {
                    if validated == nil {
                        Text(validationHint).foregroundStyle(.red)
                    } else if let validated, validated.value != input {
                        Text("프로필에는 ‘\(validated.value)’로 표시돼요.")
                    } else {
                        Text("메모를 저장하면 이 값이 프로필에 반영돼요.")
                    }
                }
            }
            .navigationTitle("제안 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("선택") {
                        guard let validated else { return }
                        select(validated)
                        dismiss()
                    }
                    .disabled(validated == nil)
                    .accessibilityIdentifier("memo.correction.select")
                }
            }
            .onAppear { focused = true }
        }
    }

    private var keyboard: UIKeyboardType {
        switch source.field {
        case .phone: .phonePad
        case .instagram, .mbti: .asciiCapable
        default: .default
        }
    }

    private var validationHint: String {
        switch source.field {
        case .phone: "전화번호의 숫자와 국가번호를 확인해 주세요."
        case .instagram: "인스타그램 아이디나 프로필 주소를 입력해 주세요."
        case .mbti: "ENFP처럼 네 글자로 입력해 주세요."
        case .occupation, .organization: "80자 이내로 입력해 주세요."
        default: "쉼표나 가운뎃점 없이 한 항목을 40자 이내로 입력해 주세요."
        }
    }
}
