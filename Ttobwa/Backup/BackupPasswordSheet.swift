import SwiftData
import SwiftUI

struct BackupPasswordSheet: View {
    enum Action: Identifiable, Sendable {
        case create
        case unlock(SecureBackup)

        var id: String { isCreating ? "create" : "unlock" }
        var isCreating: Bool {
            if case .create = self { return true }
            return false
        }
    }

    enum Output: Sendable {
        case encrypted(Data)
        case preview(BackupPreview)
    }

    let action: Action
    let completed: (Output) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @State private var password = ""
    @State private var confirmation = ""
    @State private var errorMessage: String?
    @State private var working = false
    @FocusState private var focus: Field?

    private enum Field { case password, confirmation }

    private var canContinue: Bool {
        guard !working else { return false }
        if action.isCreating {
            return SecureBackup.canCreate(password: password) && password == confirmation
        }
        return SecureBackup.canUnlock(password: password)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(action.isCreating ? "새 백업 암호" : "백업 암호", text: $password)
                        .focused($focus, equals: .password)
                        .submitLabel(action.isCreating ? .next : .done)
                        .onSubmit {
                            if action.isCreating { focus = .confirmation } else { submit() }
                        }
                        .accessibilityIdentifier("backup.password")
                    if action.isCreating {
                        SecureField("암호 다시 입력", text: $confirmation)
                            .focused($focus, equals: .confirmation)
                            .submitLabel(.done)
                            .onSubmit(submit)
                            .accessibilityIdentifier("backup.confirm")
                    }
                } header: {
                    Text(action.isCreating ? "이 파일에 사용할 암호" : "백업을 만들 때 설정한 암호")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if action.isCreating {
                            Text("앞뒤 공백을 제외하고 12자 이상 입력하세요. 길고 기억하기 쉬운 문장을 권해요.")
                            if !confirmation.isEmpty && password != confirmation {
                                Text("두 암호가 달라요.").foregroundStyle(.red)
                            }
                        }
                        if !password.isEmpty && !SecureBackup.canUnlock(password: password) {
                            Text("암호는 1,024바이트까지 사용할 수 있어요.").foregroundStyle(.red)
                        }
                        if let errorMessage {
                            Text(errorMessage).foregroundStyle(.red)
                        }
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive()
                .disabled(working)

                Section {
                    Label {
                        Text("또봐는 암호를 저장하지 않아요. 암호를 잊으면 이 파일에서 기록을 복원할 수 없어요.")
                            .font(.subheadline)
                    } icon: {
                        Image(systemName: "lock.shield").foregroundStyle(Color.forest)
                    }
                }

                Section {
                    Button(action.isCreating ? "암호화하고 저장 위치 선택" : "복원할 기록 확인", action: submit)
                        .disabled(!canContinue)
                        .accessibilityIdentifier("backup.submit")
                    if working { ProgressView(action.isCreating ? "암호화하고 있어요" : "백업을 확인하고 있어요") }
                }
            }
            .navigationTitle(action.isCreating ? "암호화 백업" : "백업 열기")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }.disabled(working)
                }
            }
            .onAppear { focus = .password }
            .onDisappear { clearFields() }
            .onChange(of: phase) { _, value in
                if value == .background { clearFields() }
            }
        }
        .interactiveDismissDisabled(working)
    }

    private func clearFields() {
        password = ""
        confirmation = ""
    }

    private func submit() {
        guard canContinue else { return }
        let store = BackupStore(container: context.container)
        let operation = action
        let input = password
        clearFields()
        focus = nil
        working = true
        errorMessage = nil
        Task { @MainActor in
            do {
                let output = try await Task.detached(priority: .userInitiated) { () -> Output in
                    switch operation {
                    case .create:
                        return .encrypted(try SecureBackup.seal(store.export(), password: input))
                    case .unlock(let file):
                        return .preview(try store.preview(file.open(password: input)))
                    }
                }.value
                completed(output)
                dismiss()
            } catch {
                working = false
                errorMessage = (error as? BackupFailure)?.errorDescription ?? "처리하지 못했어요. 다시 시도해 주세요."
                focus = .password
            }
        }
    }
}
