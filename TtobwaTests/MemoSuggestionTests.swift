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

extension MemoSuggestionTests {
    func testEnumeratedPreferencesInSentences() {
        let text = "딸기랑 수박을 좋아하고 매운 음식을 싫어해. 농구와 실내 수영을 시작했대."
        XCTAssertEqual(Set(MemoParser.suggestions(in: text)), [
            .init(field: .likes, value: "딸기"), .init(field: .likes, value: "수박"),
            .init(field: .dislikes, value: "매운 음식"),
            .init(field: .hobbies, value: "농구"), .init(field: .hobbies, value: "실내 수영")
        ])
        let more = "민지는 참외, 사과와 귤을 좋아해. 치즈케이크하고 빵이랑 우유를 안 좋아함."
        XCTAssertEqual(Set(MemoParser.suggestions(in: more)), [
            .init(field: .likes, value: "참외"), .init(field: .likes, value: "사과"),
            .init(field: .likes, value: "귤"), .init(field: .dislikes, value: "치즈케이크"),
            .init(field: .dislikes, value: "빵"), .init(field: .dislikes, value: "우유")
        ])
    }

    func testHeadingAndConjugatedNegatives() {
        let text = "취미는 독서와 수영이다. 좋아하는 음식은 아이스 라떼랑 쿠키. 오이와 당근을 좋아하진 않아."
        XCTAssertEqual(Set(MemoParser.suggestions(in: text)), [
            .init(field: .hobbies, value: "독서"), .init(field: .hobbies, value: "수영"),
            .init(field: .likes, value: "아이스 라떼"), .init(field: .likes, value: "쿠키"),
            .init(field: .dislikes, value: "오이"), .init(field: .dislikes, value: "당근")
        ])
        XCTAssertTrue(MemoParser.suggestions(in: "감자를 싫어하지는 않아. 딸기를 싫어하진 않는다.").isEmpty)
    }

    func testListsPreserveClausesAndResolveContradictions() {
        let text = "ENFP, 딸기를 좋아하고 커피를 싫어해. 커피랑 단 음식을 좋아한다."
        XCTAssertEqual(Set(MemoParser.suggestions(in: text)), [
            .init(field: .mbti, value: "ENFP"),
            .init(field: .likes, value: "딸기"), .init(field: .likes, value: "단 음식")
        ])
        let favorites = "좋아하는 것은 오이랑 토마토, 싫어하는 음식은 가지"
        XCTAssertEqual(Set(MemoParser.suggestions(in: favorites)), [
            .init(field: .likes, value: "오이"), .init(field: .likes, value: "토마토"),
            .init(field: .dislikes, value: "가지")
        ])
        XCTAssertFalse(MemoParser.suggestions(in: "사과 주스를 좋아해").contains(.init(field: .likes, value: "사")))
    }
}

extension MemoSuggestionTests {
    func testCorrectionsStayOptInAndExpireAlongsideSource() throws {
        var review = MemoReview()
        let draft = "라떼를 좋아해. 인스타: @summer"
        let source = try XCTUnwrap(MemoParser.suggestions(in: draft).first)
        let corrected = try XCTUnwrap(source.field.validated("아이스 라떼"))
        review.update([source])
        XCTAssertTrue(review.choices.isEmpty)
        review.select(corrected, for: source)
        XCTAssertEqual(review.choices, [corrected])
        XCTAssertEqual(source.value, "라떼")
        review.setSelected(false, for: source)
        XCTAssertTrue(review.choices.isEmpty)
        review.setSelected(true, for: source)
        review.update(MemoParser.suggestions(in: "라떼를 좋아해.\n직업: 교사"))
        XCTAssertEqual(review.choices, [corrected])
        review.update(MemoParser.suggestions(in: "등산이 취미래"))
        review.update([source])
        XCTAssertTrue(review.choices.isEmpty)
        XCTAssertEqual(review.value(for: source), source)
    }

    func testCorrectionsValidateFormatsAndDetectNewContradictions() throws {
        typealias Field = MemoSuggestion.Field
        XCTAssertNil(Field.phone.validated("010-0000-0000#"))
        XCTAssertNil(Field.likes.validated("바나나, 포도"))
        XCTAssertNil(Field.instagram.validated("https://example.com/mira"))
        XCTAssertNil(Field.mbti.validated("ENFN"))
        XCTAssertEqual(Field.mbti.validated("istj")?.value, "ISTJ")
        XCTAssertEqual(Field.instagram.validated("@winter")?.value, "winter")
        let like = try XCTUnwrap(Field.likes.validated("녹차 라떼"))
        let dislike = try XCTUnwrap(Field.dislikes.validated("커피"))
        var review = MemoReview()
        review.update([like, dislike])
        review.setSelected(true, for: like)
        review.select(try XCTUnwrap(Field.dislikes.validated("녹차라떼")), for: dislike)
        XCTAssertTrue(review.hasContradiction)
        review.setSelected(false, for: like)
        XCTAssertFalse(review.hasContradiction)
    }
}

extension MemoSuggestionTests {
    func testReversedWordOrderKeepsAdjacentClausesSeparate() {
        let text = "취미는 수영과 조깅이고 좋아하는 건 딸기. 좋아하는 음식은 마라탕, 소고기는 싫어해."
        XCTAssertEqual(Set(MemoParser.suggestions(in: text)), [
            .init(field: .hobbies, value: "수영"), .init(field: .hobbies, value: "조깅"),
            .init(field: .likes, value: "딸기"), .init(field: .likes, value: "마라탕"),
            .init(field: .dislikes, value: "소고기")
        ])
    }

    func testQuestionsDoubleNegationAndUnknownAnswersAreNotFacts() {
        XCTAssertTrue(MemoParser.suggestions(in: "딸기를 좋아할까? 오이는 안 좋아하진 않아. 취미는 아직 모르겠다.").isEmpty)
        XCTAssertEqual(MemoParser.suggestions(in: "수영을 취미로 배워요"), [.init(field: .hobbies, value: "수영")])
        XCTAssertEqual(MemoParser.suggestions(in: "아보카도 좋아해"), [.init(field: .likes, value: "아보카도")])
    }
}
