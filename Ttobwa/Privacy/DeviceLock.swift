import LocalAuthentication
import SwiftUI

@MainActor
final class DeviceLock: ObservableObject {
    private static let key = "privacy.lockWhenBackgrounded"
    @Published private(set) var session = LockSession(enabled: UserDefaults.standard.bool(forKey: key))
    @Published private(set) var notice: String?
    private var context: LAContext?

    func lock() {
        session.lock()
        context?.invalidate()
        context = nil
        notice = nil
    }

    func authenticate(_ action: LockSession.Action) {
        guard let request = session.begin(action) else { return }
        notice = nil
        let authenticator = LAContext()
        var error: NSError?
        guard authenticator.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            session.finish(request, authenticated: false)
            notice = "설정에서 기기 암호를 설정한 다음 다시 시도해 주세요."
            return
        }
        context = authenticator
        let reason = action == .unlock ? "또봐의 기록을 확인합니다." : "또봐의 잠금 설정을 변경합니다."
        Task {
            do {
                let success = try await authenticator.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
                guard session.requestID == request else { return }
                session.finish(request, authenticated: success)
                if success, case .setEnabled = action {
                    UserDefaults.standard.set(session.enabled, forKey: Self.key)
                }
            } catch {
                guard session.requestID == request else { return }
                session.finish(request, authenticated: false)
                let code = (error as? LAError)?.code
                if code == .passcodeNotSet {
                    notice = "설정에서 기기 암호를 설정한 다음 다시 시도해 주세요."
                } else if code != .userCancel && code != .systemCancel && code != .appCancel {
                    notice = "인증하지 못했어요. 다시 시도해 주세요."
                }
            }
            context = nil
        }
    }
}

struct LockSection: View {
    @EnvironmentObject private var lock: DeviceLock

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { lock.session.enabled },
                set: { lock.authenticate(.setEnabled($0)) }
            )) {
                Label("앱 잠금", systemImage: "lock")
            }
            .disabled(lock.session.requestID != nil)

            if lock.session.enabled {
                Button("지금 잠그기", systemImage: "lock.fill") { lock.lock() }
                    .disabled(lock.session.requestID != nil)
            }
        } header: {
            Text("개인정보 보호")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let notice = lock.notice {
                    Text(notice).foregroundStyle(.red)
                }
                Text("앱 전환 화면에서는 항상 기록을 가려요. 잠금을 켜면 앱으로 돌아올 때 Face ID, Touch ID 또는 기기 암호로 본인을 확인해요.")
            }
        }
    }
}
