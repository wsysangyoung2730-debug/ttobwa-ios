import Foundation

/// A name belongs to a profile. An empty group disappears when its last member leaves.
struct SocialCircle: Identifiable, Equatable {
    let name: String
    var id: String { name.lowercased() }
    private(set) var count = 1

    static func clean(_ input: String) -> String {
        let value = input.trimmed.drop(while: { $0 == "#" || $0.isWhitespace })
        return value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func unique(_ names: [String]) -> [String] {
        var seen: Set<String> = []
        return names.map(clean).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    static func directory(_ people: [Person]) -> [SocialCircle] {
        var groups: [String: SocialCircle] = [:]
        for person in people {
            for name in person.circles {
                let key = name.lowercased()
                if groups[key] == nil {
                    groups[key] = SocialCircle(name: name)
                } else {
                    groups[key]?.count += 1
                }
            }
        }
        return groups.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

enum CircleFilter: Hashable {
    case all
    case unassigned
    case group(String)

    func matches(_ person: Person) -> Bool {
        switch self {
        case .all: true
        case .unassigned: person.circles.isEmpty
        case .group(let key): person.circles.contains { $0.lowercased() == key }
        }
    }

    func selectedName(in groups: [SocialCircle]) -> String? {
        guard case .group(let key) = self else { return nil }
        return groups.first { $0.id == key }?.name
    }
}
