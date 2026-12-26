import Foundation

enum PeopleOrder: String, CaseIterable {
    case name = "이름순"
    case newest = "최근 등록순"
    case updated = "최근 수정순"
    case met = "첫 만남 최신순"

    func sorted(_ people: [Person], relation: Relation?, query: String, circle: CircleFilter = .all) -> [Person] {
        let search = RecordSearch(query)
        return people.filter {
            (relation == nil || $0.relation == relation) && circle.matches($0) && search.matches($0)
        }.sorted { left, right in
            switch self {
            case .newest where left.createdAt != right.createdAt:
                return left.createdAt > right.createdAt
            case .updated where left.updatedAt != right.updatedAt:
                return left.updatedAt > right.updatedAt
            case .met where left.metDate != right.metDate:
                return (left.metDate ?? .distantPast) > (right.metDate ?? .distantPast)
            default:
                let comparison = left.name.localizedStandardCompare(right.name)
                return comparison == .orderedSame
                    ? left.id.uuidString < right.id.uuidString
                    : comparison == .orderedAscending
            }
        }
    }
}
