import Foundation

/// 알림에는 사람 이름, 연락처, 할 일 내용이 포함되지 않는다.
struct AlertSchedule: Equatable {
    struct Request: Equatable {
        let id: UUID
        let date: Date
        var identifier: String { "\(prefix)\(id.uuidString).\(Int(date.timeIntervalSince1970))" }
    }

    static let prefix = "ttobwa.followup."
    static let capacity = 60
    let requests: [Request]

    init(_ items: [FollowUp]) {
        requests = FollowUp.upcoming(items).compactMap { item in
            guard item.wantsAlert, item.person != nil else { return nil }
            return Request(id: item.id, date: item.dueAt)
        }
    }

    func upcoming(now: Date) -> [Request] {
        Array(requests.lazy.filter { $0.date > now }.prefix(Self.capacity))
    }

    func obsolete(in identifiers: [String], now: Date) -> [String] {
        let valid = Set(upcoming(now: now).map(\.identifier))
        return identifiers.filter { $0.hasPrefix(Self.prefix) && !valid.contains($0) }
    }
}
