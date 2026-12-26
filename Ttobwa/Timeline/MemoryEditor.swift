import SwiftData
import SwiftUI

struct MemoryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var loadingPhoto = false
    @State private var draft: MemoryDraft
    @State private var confirmingDiscard = false
    @State private var saveFailed = false
    @State private var missingParticipant = false
    @FocusState private var titleFocused: Bool

    private let person: Person
    private let original: MemoryDraft

    init(person: Person, event: MemoryEvent?, initialDate: Date = .now) {
        self.init(person: person, source: .memory(event), initialDate: initialDate)
    }

    init(firstMeetingOf person: Person) {
        self.init(person: person, source: .firstMeeting)
    }

    private init(person: Person, source: MemoryDraft.Source, initialDate: Date = .now) {
        self.person = person
        let draft = MemoryDraft(person: person, source: source, initialDate: initialDate)
        original = draft
        _draft = State(initialValue: draft)
    }

    private var navigationTitle: String {
        switch draft.source {
        case .firstMeeting: "첫 만남 편집"
        case .memory(nil): "추억 추가"
        case .memory: "추억 편집"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if draft.source == .firstMeeting {
                    meetingFields
                } else {
                    memoryFields
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if draft == original { dismiss() } else { confirmingDiscard = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save)
                        .disabled(!draft.canSave || loadingPhoto)
                        .accessibilityIdentifier("memory.save")
                }
            }
            .alert("변경 사항을 버릴까요?", isPresented: $confirmingDiscard) {
                Button("버리기", role: .destructive) { dismiss() }
                Button("계속 작성", role: .cancel) {}
            }
            .alert("변경 사항을 저장하지 못했어요", isPresented: $saveFailed) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(missingParticipant
                     ? "선택한 사람 중 삭제된 프로필이 있어요. 함께한 사람을 다시 선택해 주세요."
                     : "저장 공간을 확인한 후 다시 시도해 주세요.")
            }
            .onAppear {
                if draft.source == .memory(nil) && draft.title.isEmpty { titleFocused = true }
            }
        }
        .interactiveDismissDisabled(draft != original)
    }

    @ViewBuilder private var memoryFields: some View {
        Section {
            TextField("제목 (필수)", text: $draft.title)
                .focused($titleFocused)
                .accessibilityIdentifier("memory.title")
            DatePicker("날짜", selection: $draft.date, displayedComponents: .date)
                .environment(\.locale, Locale(identifier: "ko_KR"))
                .accessibilityIdentifier("memory.date")
            TextField("장소", text: $draft.place)
            if draft.source == .memory(nil) {
                MemoryParticipants(primary: person, selection: $draft.additionalPersonIDs)
            }
        } header: {
            Text(person.name)
        } footer: {
            if !draft.additionalPersonIDs.isEmpty {
                Text("선택한 \(draft.additionalPersonIDs.count + 1)명의 타임라인에 따로 저장해요. 상대에게 전송되지 않아요.")
            }
        }
        Section("이야기") {
            TextField("함께한 순간을 기록해 보세요.", text: $draft.details, axis: .vertical)
                .lineLimit(4...12)
                .accessibilityIdentifier("memory.details")
        }
        Section("사진") {
            PhotoField(data: $draft.photo, isPortrait: false, loading: $loadingPhoto)
        }
    }

    private var meetingFields: some View {
        Section {
            TextField("어디서 만났나요?", text: $draft.place)
            TextField("알게 된 계기", text: $draft.details, axis: .vertical)
                .lineLimit(1...5)
            if draft.hasDate {
                let today = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: .now) ?? .now
                DatePicker("날짜", selection: $draft.date, in: ...today, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "ko_KR"))
                Button("날짜 지우기", role: .destructive) { draft.hasDate = false }
            } else {
                Button("첫 만남 날짜 추가", systemImage: "calendar.badge.plus") { draft.hasDate = true }
            }
        } header: {
            Text(person.name)
        } footer: {
            Text("프로필의 첫 만남도 함께 바뀌어요. 날짜를 지우면 타임라인에서 첫 만남이 사라져요.")
        }
    }

    private func save() {
        guard draft.canSave else { return }
        do {
            try draft.save(for: person, in: context)
            dismiss()
        } catch {
            missingParticipant = error is MemoryDraft.SaveError
            saveFailed = true
        }
    }
}
