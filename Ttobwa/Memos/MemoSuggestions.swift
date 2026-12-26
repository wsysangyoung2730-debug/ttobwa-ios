import Foundation

/// 로컬에서 추출한 후보는 저장할 때 직접 선택한 항목만 반영한다.
struct MemoSuggestion: Hashable, Identifiable {
    var id: Self { self }

    enum Field: String {
        case mbti = "MBTI"
        case likes = "좋아해요"
        case dislikes = "싫어해요"
        case hobbies = "취미"
        case organization = "소속"
        case occupation = "직업"
        case instagram = "인스타그램"
        case phone = "전화번호"

        var allowsMultiple: Bool {
            switch self {
            case .likes, .dislikes, .hobbies: true
            default: false
            }
        }

        func validated(_ input: String) -> MemoSuggestion? {
            var value = input.trimmed
            guard !value.isEmpty, !value.contains(where: \.isNewline) else { return nil }
            switch self {
            case .phone:
                guard value.count <= 32, ProfileContact.phoneURL(value) != nil else { return nil }
            case .instagram:
                guard let handle = ProfileContact.handle(value) else { return nil }
                value = handle
            case .mbti:
                value = value.uppercased()
                guard value.range(of: #"^[IE][NS][TF][JP]$"#, options: .regularExpression) != nil else { return nil }
            case .likes, .dislikes, .hobbies:
                guard value.count <= 40, !value.contains(where: { ",，·".contains($0) }) else { return nil }
            case .organization, .occupation:
                guard value.count <= 80 else { return nil }
            }
            return MemoSuggestion(field: self, value: value)
        }

        var opposite: Field? {
            switch self {
            case .likes: .dislikes
            case .dislikes: .likes
            default: nil
            }
        }
    }

    let field: Field
    let value: String

    fileprivate var key: String {
        if field == .phone, let number = ProfileContact.phoneKey(value) { return number }
        return Self.normalized(value)
    }

    fileprivate static func normalized(_ text: String) -> String {
        text.filter { !$0.isWhitespace }.lowercased()
    }
}

/// 선택과 수정은 원래 후보에 연결한다. 원문을 고쳐 후보가 사라지면 수정본도 함께 버린다.
struct MemoReview {
    private(set) var suggestions: [MemoSuggestion] = []
    private(set) var selected: Set<MemoSuggestion> = []
    private var corrections: [MemoSuggestion: MemoSuggestion] = [:]

    mutating func update(_ suggestions: [MemoSuggestion]) {
        self.suggestions = suggestions
        let current = Set(suggestions)
        selected.formIntersection(current)
        corrections = corrections.filter { current.contains($0.key) }
    }

    func value(for source: MemoSuggestion) -> MemoSuggestion {
        corrections[source] ?? source
    }

    mutating func setSelected(_ active: Bool, for source: MemoSuggestion) {
        if active { selected.insert(source) } else { selected.remove(source) }
    }

    mutating func select(_ replacement: MemoSuggestion, for source: MemoSuggestion) {
        guard source.field == replacement.field, suggestions.contains(source) else { return }
        corrections[source] = replacement == source ? nil : replacement
        selected.insert(source)
    }

    var choices: [MemoSuggestion] {
        suggestions.filter(selected.contains).map(value(for:))
    }

    var hasContradiction: Bool {
        let items = choices
        let likes = Set(items.filter { $0.field == .likes }.map(\.key))
        return items.contains { $0.field == .dislikes && likes.contains($0.key) }
    }
}

struct MemoProfile {
    typealias Field = MemoSuggestion.Field
    var values: [Field: String]

    private func items(for field: Field) -> [String] {
        (values[field] ?? "").components(separatedBy: CharacterSet(charactersIn: ",，·\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    func contains(_ suggestion: MemoSuggestion) -> Bool {
        if !suggestion.field.allowsMultiple {
            guard let existing = values[suggestion.field] else { return false }
            return suggestion.field.validated(existing)?.key == suggestion.key
        }
        return items(for: suggestion.field).contains { MemoSuggestion.normalized($0) == suggestion.key }
    }

    /// 기존 목록에는 덧붙이되, 상충하는 선호도나 MBTI 변경은 확인 문구를 함께 돌려준다.
    func applying(_ choices: [MemoSuggestion]) -> (profile: Self, conflicts: [String]) {
        var result = self
        var conflicts: [String] = []
        for suggestion in choices where !result.contains(suggestion) {
            let field = suggestion.field
            let previous = (result.values[field] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !field.allowsMultiple {
                if !previous.isEmpty {
                    conflicts.append("\(field.rawValue)  \(previous) → \(suggestion.value)")
                }
                result.values[field] = suggestion.value
                continue
            }
            if let opposite = field.opposite, result.contains(.init(field: opposite, value: suggestion.value)) {
                conflicts.append("\(suggestion.value)  \(opposite.rawValue) → \(field.rawValue)")
                result.values[opposite] = result.items(for: opposite)
                    .filter { MemoSuggestion.normalized($0) != suggestion.key }
                    .joined(separator: ", ")
            }
            result.values[field] = previous.isEmpty ? suggestion.value : "\(previous), \(suggestion.value)"
        }
        return (result, conflicts)
    }
}

enum MemoParser {
    private typealias Field = MemoSuggestion.Field

    // 조사 앞의 한 단어와 흔히 쓰는 수식어만 인식한다. 문장 전체를 프로필에 넣지 않는다.
    private static let noun = #"(?<![\p{L}\d])((?:(?:아이스|따뜻한|차가운|뜨거운|매운|달콤한|달달한|짠|신|단|바닐라|민트|실내|야외|반려|인디|클래식|흰|검은|디카페인)\s+){0,3}[\p{L}\d+&-]{1,28}?)"#
    private static let object = #"(?:을|를|은|는)?\s*"#
    private static let negation = #"(?:하지(?:는|도)?|하진|하질)\s*않"#
    private static let uncertain = #"하는(?:\h|$)|하나\?|하니\?|해(?:요)?\?|할까|할지"#
    private static let join = #"(\h*[,，·]\h*(?:그리고\h+)?|(?:이랑|랑|하고|와|과)\h+|\h+및\h+)"#
    private static let previous = try? NSRegularExpression(pattern: noun + join + "$")
    private static let next = try? NSRegularExpression(pattern: noun + join)
    private static let answer = try? NSRegularExpression(
        pattern: noun + #"(?:이다|다|예요|이에요|라고|이래|입니다|이고|을|를)?(?=\s|[.,!?]|$)"#
    )
    private static let headings: [(Field, NSRegularExpression)] = [
        (.hobbies, #"취미(?:는|가|로)\h*(?!\h*(?:시작|배우|배워|즐기|즐겨|삼))"#),
        (.likes, #"(?<!안\h)좋아하는\h*(?:건|(?:것|음식|거|메뉴)[은는이가])\h*"#),
        (.dislikes, #"(?<!안\h)싫어하는\h*(?:건|(?:것|음식|거|메뉴)[은는이가])\h*"#)
    ].compactMap { field, pattern in
        (try? NSRegularExpression(pattern: pattern)).map { (field, $0) }
    }

    private static let rules: [(Field, NSRegularExpression)] = [
        (.mbti, #"(?i)(?<![a-z0-9])([ie][ns][tf][jp])(?![a-z0-9]|(?:-[at])?[이가]?\s*아니)"#),
        (.dislikes, noun + object + #"(?:(?:별로|전혀|정말|너무|잘|많이)\s*)?(?:안\s*좋아(?!"# +
            negation + ")|좋아" + negation + "|싫어(?!" + negation + "|" + uncertain + "))"),
        (.likes, noun + object + #"(?:(?:진짜|정말|가장|너무|제일|엄청|특히|많이)\s*)?좋아(?!"# +
            negation + "|" + uncertain + ")"),
        (.likes, #"(?:무조건|항상|늘|주로)\s+"# + noun + object + #"(?:먹|마시|마셔|시켜|주문)"#),
        (.hobbies, noun + #"(?:을|를)\s*(?:취미로\s*)?(?:새로\s*)?(?:시작|배우|배워|즐기|즐겨)"#),
        (.hobbies, noun + #"(?:이|가)\s*취미"#)
    ].compactMap { field, pattern in
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            assertionFailure("잘못된 메모 분류 규칙")
            return nil
        }
        return (field, regex)
    }

    // 조사로 연결된 명사만 따라가고 앞 문장의 서술어나 MBTI에서 멈춘다.
    private static func joinedItem(_ match: NSTextCheckingResult, in text: String) -> String? {
        guard let span = Range(match.range(at: 1), in: text),
              let separator = Range(match.range(at: 2), in: text) else { return nil }
        let item = String(text[span])
        guard Field.mbti.validated(item) == nil,
              !["좋아", "싫어", "하고", "시작", "즐겨", "배우", "요즘", "그리고"].contains(item),
              !["하고", "하고요", "어요", "는데", "한다", "했다", "좋아해", "싫어해"].contains(where: item.hasSuffix)
        else { return nil }
        // '사과 주스'의 '과'처럼 단어 끝을 조사로 읽지 않도록 앞 글자의 받침을 확인한다.
        if let scalar = item.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(scalar) {
            let particle = String(text[separator]).trimmed
            let hasFinal = (scalar - 0xAC00) % 28 != 0
            if particle == "이랑" && !hasFinal { return item + "이" }
            if particle == "과" && !hasFinal { return nil }
            if ["와", "랑"].contains(particle) && hasFinal { return nil }
        }
        return item
    }

    // '딸기랑 수박을 좋아해'는 서술어와 가까운 수박에서 출발한다.
    private static func preceding(_ prefix: Substring) -> [String] {
        var remaining = prefix
        var items: [String] = []
        for _ in 0..<12 {
            let sample = String(remaining.suffix(80))
            guard let match = previous?.firstMatch(in: sample, range: NSRange(sample.startIndex..., in: sample)),
                  let item = joinedItem(match, in: sample), let span = Range(match.range, in: sample)
            else { break }
            // ‘좋아하는 음식은 피자, 고기는 싫어해’에서 쉼표 앞은 이미 다른 절에 속한다.
            let before = String(sample[..<span.lowerBound]).trimmed
            if ["음식은", "음식이", "것은", "메뉴는", "거는", "취미는", "하는 건"].contains(where: before.hasSuffix) {
                break
            }
            items.append(item)
            remaining = remaining.dropLast(sample[span].count)
        }
        return items.reversed()
    }

    // '취미는 독서와 수영'은 항목 이름 다음부터 순서대로 읽는다.
    private static func following(_ suffix: Substring) -> [String] {
        var remaining = suffix
        var items: [String] = []
        for _ in 0..<12 {
            let sample = String(remaining.prefix(80))
            let range = NSRange(sample.startIndex..., in: sample)
            if let match = next?.firstMatch(in: sample, options: .anchored, range: range),
               let item = joinedItem(match, in: sample), let span = Range(match.range, in: sample) {
                items.append(item)
                remaining = remaining.dropFirst(sample[span].count)
            } else {
                if let match = answer?.firstMatch(in: sample, options: .anchored, range: range),
                   let span = Range(match.range(at: 1), in: sample) {
                    let last = String(sample[span])
                    let remainder = String(sample[span.upperBound...]).trimmed
                    let startsNewClause = ["싫어", "좋아", "안 ", "별로", "취미"].contains(where: remainder.hasPrefix)
                    if !startsNewClause && !["싫어하는", "좋아하는", "취미는", "취미가", "취미로", "MBTI는", "소속은"].contains(last) {
                        items.append(last)
                    }
                }
                break
            }
        }
        return items
    }

    private static let labels: [String: Field] = [
        "취미": .hobbies, "좋아해요": .likes, "좋아하는것": .likes, "좋아하는음식": .likes,
        "싫어해요": .dislikes, "싫어하는것": .dislikes, "싫어하는음식": .dislikes,
        "소속": .organization, "회사": .organization, "학교": .organization,
        "직업": .occupation, "직무": .occupation, "인스타": .instagram, "인스타그램": .instagram,
        "instagram": .instagram, "전화": .phone, "전화번호": .phone, "연락처": .phone
    ]

    static func suggestions(in text: String) -> [MemoSuggestion] {
        var found: [MemoSuggestion] = []
        var seen: [Field: Set<String>] = [:]

        func add(_ value: String, to field: Field) {
            guard let item = field.validated(value) else { return }
            if field.allowsMultiple &&
                ["안", "많이", "별로", "싫어", "정말", "너무", "잘", "건", "것", "특히", "제일", "전혀",
                 "아직", "딱히", "없어", "없음", "몰라", "모름", "이거", "그거", "뭐"].contains(item.value) {
                return
            }
            if seen[field, default: []].insert(item.key).inserted {
                found.append(item)
            }
        }

        // 연락처는 항목을 명시한 경우에만 제안한다. 주소나 계정에 든 문자는 문장으로 해석하지 않는다.
        for line in text.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isNewline) {
            let source = line.replacingOccurrences(
                of: #"[,，;|·]\h*(?=[가-힣A-Za-z ]{1,14}[:：])"#, with: "\n", options: .regularExpression
            )
            for fragment in source.split(separator: "\n") {
                let parts = fragment.split(maxSplits: 1, omittingEmptySubsequences: false,
                                           whereSeparator: { $0 == ":" || $0 == "：" })
                if parts.count == 2, let field = labels[MemoSuggestion.normalized(String(parts[0]))] {
                    if field.allowsMultiple {
                        for part in parts[1].split(whereSeparator: { ",，·".contains($0) }) {
                            add(String(part), to: field)
                        }
                    } else {
                        add(String(parts[1]), to: field)
                    }
                    continue
                }

                let sentence = String(fragment)
                let range = NSRange(sentence.startIndex..., in: sentence)
                for (field, regex) in rules {
                    for match in regex.matches(in: sentence, range: range) {
                        guard let span = Range(match.range(at: 1), in: sentence) else { continue }
                        if field.allowsMultiple {
                            for item in preceding(sentence[..<span.lowerBound]) { add(item, to: field) }
                        }
                        add(String(sentence[span]), to: field)
                    }
                }
                for (field, regex) in headings {
                    for match in regex.matches(in: sentence, range: range) {
                        guard let span = Range(match.range, in: sentence) else { continue }
                        for item in following(sentence[span.upperBound...]) { add(item, to: field) }
                    }
                }
            }
        }

        // 한 메모에 상반된 선호나 서로 다른 단일 값이 나오면 어느 쪽도 단정하지 않는다.
        return found.filter { item in
            if !item.field.allowsMultiple { return seen[item.field]?.count == 1 }
            guard let opposite = item.field.opposite else { return true }
            return seen[opposite]?.contains(item.key) != true
        }
    }
}
