import Foundation

/// 인증 도중 다시 백그라운드로 전환하면 이전 요청의 성공 응답도 무효가 된다.
struct LockSession {
    enum Action: Equatable {
        case unlock
        case setEnabled(Bool)
    }

    private(set) var enabled: Bool
    private(set) var locked: Bool
    private(set) var requestID: UUID?
    private var action: Action?

    init(enabled: Bool) {
        self.enabled = enabled
        locked = enabled
    }

    mutating func begin(_ action: Action) -> UUID? {
        guard requestID == nil else { return nil }
        switch action {
        case .unlock: guard locked else { return nil }
        case .setEnabled(let value): guard !locked, enabled != value else { return nil }
        }
        self.action = action
        requestID = UUID()
        return requestID
    }

    mutating func finish(_ id: UUID, authenticated: Bool) {
        guard id == requestID, let action else { return }
        clearRequest()
        guard authenticated else { return }
        switch action {
        case .unlock: locked = false
        case .setEnabled(let value): enabled = value
        }
    }

    mutating func lock() {
        clearRequest()
        locked = enabled
    }

    private mutating func clearRequest() {
        requestID = nil
        action = nil
    }
}
