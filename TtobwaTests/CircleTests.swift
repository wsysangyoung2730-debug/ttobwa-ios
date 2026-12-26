import SwiftData
import XCTest
@testable import Ttobwa

final class CircleTests: XCTestCase {
    func testDraftKeepsEachMembershipOnceAndCanRemoveAll() {
        let person = Person(name: "정원")
        person.circles = ["  #독서   모임 ", "독서 모임", " # ", " Swift ", "swift", "작곡, 작사"]
        XCTAssertEqual(person.circles, ["독서 모임", "Swift", "작곡, 작사"])
        var draft = ProfileDraft(person: person)
        XCTAssertEqual(draft.circles, person.circles)
        draft.circles = ["#러닝\n크루", " \t "]
        XCTAssertEqual(person.circles.first, "독서 모임")
        draft.apply(to: person)
        XCTAssertEqual(person.circles, ["러닝 크루"])
        draft.circles = []
        draft.apply(to: person)
        XCTAssertTrue(person.circles.isEmpty)
    }

    func testDirectoryCountsEachMemberOnceAndDropsEmptyGroups() throws {
        let a = Person(name: "수영")
        let b = Person(name: "희원")
        a.circles = ["영화", "iOS", "ios"]
        b.circles = ["IOS"]
        let groups = SocialCircle.directory([a, b])
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups.first { $0.id == "ios" }?.count, 2)
        XCTAssertEqual(groups.first { $0.id == "영화" }?.count, 1)
        XCTAssertEqual(CircleFilter.group("ios").selectedName(in: groups), "iOS")
        a.circles = []
        XCTAssertNil(CircleFilter.group("영화").selectedName(in: SocialCircle.directory([a, b])))
        XCTAssertEqual(SocialCircle.directory([a, b]).first?.count, 1)
    }

    func testFiltersComposeWithRelationAndSearch() {
        let a = Person(name: "유진")
        let b = Person(name: "하은")
        let c = Person(name: "하늘")
        a.relation = .friend
        a.circles = ["포항 영화", "수영"]
        b.circles = ["수영"]
        c.organization = "수영"
        a.likes = "홍차"
        let people = [a, b, c]
        let group = CircleFilter.group("수영")
        XCTAssertEqual(PeopleOrder.name.sorted(people, relation: nil, query: "", circle: group).map(\.name), ["유진", "하은"])
        XCTAssertEqual(PeopleOrder.name.sorted(people, relation: .friend, query: "홍차", circle: group).map(\.id), [a.id])
        XCTAssertTrue(PeopleOrder.name.sorted(people, relation: .friend, query: "하은", circle: group).isEmpty)
        XCTAssertEqual(PeopleOrder.name.sorted(people, relation: nil, query: "", circle: .unassigned).map(\.id), [c.id])
        XCTAssertTrue(a.matches("포항영화 홍차"))
        XCTAssertTrue(a.matches("#수영 #포항영화 ㅇㅈ"))
        XCTAssertTrue(c.matches("수영"))
        XCTAssertFalse(c.matches("#수영"))
    }

    func testRestoreTaggedAndLegacyProfilesTogether() throws {
        let store = try BackupStore(container: Storage.makeContainer(inMemory: true))
        let context = ModelContext(store.container)
        let member = Person(name: "라라")
        member.circles = ["대학", "영상 제작"]
        context.insert(member)
        context.insert(Person(name: "하늘"))
        try context.commitChanges()
        let export = try store.export()
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: export) as? [String: Any])
        let profiles = try XCTUnwrap(root["people"] as? [[String: Any]])
        let legacy = try XCTUnwrap(profiles.first { ($0["name"] as? String) == "하늘" })
        XCTAssertNil(legacy["circles"])

        let other = try BackupStore(container: Storage.makeContainer(inMemory: true))
        try other.restore(other.preview(BackupArchive.decode(export)))
        let people = try ModelContext(other.container).fetch(FetchDescriptor<Person>())
        XCTAssertEqual(people.first { $0.id == member.id }?.circles, ["대학", "영상 제작"])
        XCTAssertEqual(people.first { $0.name == "하늘" }?.circles, [])
    }
}
