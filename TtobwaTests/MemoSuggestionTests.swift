import XCTest
@testable import Ttobwa

final class MemoSuggestionTests: XCTestCase {
    func testSuggestionsFromConversation() {
        let text = """
        오늘 같이 밥 먹었는데 민지는 해산물을 별로 안 좋아한다고 한다.
        커피는 무조건 아이스 바닐라라떼를 먹고 MBTI는 ENFP라고 했다.
        요즘은 클라이밍을 시작했다고 한다.
        """
        XCTAssertEqual(Set(MemoParser.suggestions(in: text)), [
            .init(field: .mbti, value: "ENFP"),
            .init(field: .dislikes, value: "해산물"),
            .init(field: .likes, value: "아이스 바닐라라떼"),
            .init(field: .hobbies, value: "클라이밍")
        ])
    }

    func testNegativeExpressionsDoNotSuggestLikes() {
        let text = "마늘을 좋아하지 않는다. 매운 음식은 싫어한다. 고양이를 정말 좋아한다. 감자는 안 싫어함"
        XCTAssertEqual(Set(MemoParser.suggestions(in: text)), [
            .init(field: .dislikes, value: "마늘"),
            .init(field: .dislikes, value: "매운 음식"),
            .init(field: .likes, value: "고양이")
        ])
    }

    func testAmbiguousMentionsAreIgnored() {
        XCTAssertTrue(MemoParser.suggestions(in: "민지는 enfp, 동생은 INFP. 전에는 커피를 좋아했다. 이제 커피를 싫어한다.").isEmpty)
        XCTAssertTrue(MemoParser.suggestions(in: "어제 같이 밥 먹은 이야기. SINTPX").isEmpty)
        XCTAssertEqual(MemoParser.suggestions(in: "INTP-T가 아니라 entj"), [.init(field: .mbti, value: "ENTJ")])
    }

    func testListsNormalizeSpacesAndIgnoreDuplicates() {
        let suggestions = MemoParser.suggestions(in: "취미: 수영, 등산, 수영\n좋아하는 것： 민트 초코 · 민트초코")
        XCTAssertEqual(suggestions, [
            .init(field: .hobbies, value: "수영"),
            .init(field: .hobbies, value: "등산"),
            .init(field: .likes, value: "민트 초코")
        ])
    }

    func testOnlySelectedSuggestionsAreMerged() {
        let profile = MemoProfile(values: [.likes: "고양이, 아이스 라떼", .mbti: "INFP"])
        let choices = MemoParser.suggestions(in: "ENFP, 고양이를 좋아함. 딸기를 좋아해요.").filter { $0.field == .likes }
        XCTAssertTrue(profile.contains(.init(field: .likes, value: "아이스라떼")))
        let result = profile.applying(choices)
        XCTAssertTrue(result.conflicts.isEmpty)
        XCTAssertEqual(result.profile.values[.likes], "고양이, 아이스 라떼, 딸기")
        XCTAssertEqual(result.profile.values[.mbti], "INFP")
        XCTAssertEqual(profile.applying([]).profile.values, profile.values)
    }

    func testConflictPreviewPreservesOriginalProfile() {
        let profile = MemoProfile(values: [.likes: "커피, 우유", .dislikes: "고추", .mbti: "ISFP"])
        let result = profile.applying([
            .init(field: .dislikes, value: "커피"),
            .init(field: .mbti, value: "INTJ")
        ])
        XCTAssertEqual(result.conflicts.count, 2)
        XCTAssertEqual(result.profile.values[.likes], "우유")
        XCTAssertEqual(result.profile.values[.dislikes], "고추, 커피")
        XCTAssertEqual(result.profile.values[.mbti], "INTJ")
        XCTAssertEqual(profile.values[.likes], "커피, 우유")
        XCTAssertEqual(profile.values[.mbti], "ISFP")
    }
}

extension MemoSuggestionTests {
    func testLabeledFieldsUseContactValidationAndKeepLinkOutOfMBTI() {
        let text = """
        소속: 구름 연구소, 직업: iOS 개발자
        인스타그램： https://www.instagram.com/enfp/?igsh=abc
        연락처: +82 10-0000-1234
        """
        XCTAssertEqual(MemoParser.suggestions(in: text), [
            .init(field: .organization, value: "구름 연구소"),
            .init(field: .occupation, value: "iOS 개발자"),
            .init(field: .instagram, value: "enfp"),
            .init(field: .phone, value: "+82 10-0000-1234")
        ])
        XCTAssertTrue(MemoParser.suggestions(in: "인스타: https://example.com/mira\n전화: 010-가나다").isEmpty)
        XCTAssertTrue(MemoParser.suggestions(in: "친구 번호 010-0000-0000, @winter 따라가기").isEmpty)
    }

    func testAmbiguousAndRepeatedFields() {
        let text = "소속: 여기\n소속: 저기\n직무: 작가\n회사: 다른 곳\n전화: 010-0000-0000\n전화: +82 10 0000 0000"
        XCTAssertEqual(MemoParser.suggestions(in: text), [
            .init(field: .occupation, value: "작가"), .init(field: .phone, value: "010-0000-0000")
        ])
        let profile = MemoProfile(values: [.phone: "01000000000", .instagram: "Winter", .occupation: "기자"])
        let draft = MemoParser.suggestions(in: "연락처: +82 10-0000-0000\n인스타: @winter\n직업: 작가")
        let changes = profile.applying(draft)
        XCTAssertEqual(changes.conflicts, ["직업  기자 → 작가"])
        XCTAssertEqual(changes.profile.values[.phone], "01000000000")
        XCTAssertEqual(changes.profile.values[.instagram], "Winter")
        XCTAssertEqual(changes.profile.values[.occupation], "작가")
    }
}
