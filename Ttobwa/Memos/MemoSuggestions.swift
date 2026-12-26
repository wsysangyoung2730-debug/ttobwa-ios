import Foundation

/// 로컬에서 추출한 후보는 저장할 때 직접 선택한 항목만 반영한다.
struct MemoSuggestion: Hashable {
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
    private static let object = #"(?:을|를|은|는|만|도)?\s*"#
    private static let answer = #"([\p{L}\d+-]{1,28}?)(?:이다|다|예요|이에요|라고|이래|입니다|을|를)?(?=\s|[.,!?]|$)"#
    private static let rules: [(Field, NSRegularExpression)] = [
        (.mbti, #"(?i)(?<![a-z0-9])([ie][ns][tf][jp])(?![a-z0-9]|(?:-[at])?[이가]?\s*아니)"#),
        (.dislikes, noun + object + #"(?:(?:별로|전혀|정말|너무|잘|많이)\s*)?(?:안\s*좋아|좋아하지\s*않|싫어(?!하지\s*않))"#),
        (.likes, noun + object + #"(?:(?:진짜|정말|가장|너무|제일|엄청|특히|많이)\s*)?좋아(?!하지\s*않|하는\s*(?:것|음식|거|사람))"#),
        (.likes, #"(?:무조건|항상|늘|주로)\s+"# + noun + object + #"(?:먹|마시|마셔|시켜|주문)"#),
        (.hobbies, noun + #"(?:을|를)\s*(?:취미로\s*)?(?:새로\s*)?(?:시작|배우|배워|즐기|즐겨)"#),
        (.hobbies, noun + #"(?:이|가)\s*취미"#),
        (.hobbies, #"취미(?:는|가|로)\s*(?!시작)"# + answer),
        (.likes, #"좋아하는\s*(?:것|음식|거|메뉴)(?:은|는|가)\s*"# + answer),
        (.dislikes, #"싫어하는\s*(?:것|음식|거|메뉴)(?:은|는|가)\s*"# + answer)
    ].compactMap { field, pattern in
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            assertionFailure("잘못된 메모 분류 규칙")
            return nil
        }
        return (field, regex)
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
                ["안", "많이", "별로", "싫어", "정말", "너무", "잘", "건", "것", "특히", "제일", "전혀"].contains(item.value) {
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
                        add(String(sentence[span]), to: field)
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
