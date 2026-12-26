import Foundation

/// 검색어는 목록을 순회하기 전에 한 번만 분리한다. 각 단어는 서로 다른 필드에 있어도 된다.
struct RecordSearch {
    private let words: [Word]
    private let intent: ProfileIntent?

    init(_ query: String) {
        let text = query.precomposedStringWithCanonicalMapping.trimmed
        intent = text.contains("#") ? nil : ProfileIntent(text)
        if let number = Self.digits(in: text), number.count >= 7,
           text.hasPrefix("+") || text.hasPrefix("0") || text.contains("-") {
            words = [Word(number)]
        } else if !text.isEmpty, Self.isInitialQuery(text.withoutSpaces) {
            words = [Word(text.withoutSpaces)]
        } else {
            words = text.split(whereSeparator: \.isWhitespace).map { Word(String($0)) }
        }
    }

    func matches(_ person: Person) -> Bool {
        if let intent { return intent.matches(person) }
        guard !words.isEmpty else { return true }
        let profile = [person.organization, person.occupation, person.metPlace, person.metContext,
                       person.mbti, person.likes, person.dislikes, person.hobbies, person.traits,
                       person.instagram, person.relation.rawValue]
        let circles = person.circles
        return words.allSatisfy { word in
            if word.value.hasPrefix("#"), word.value.count > 1 {
                let tag = String(word.value.dropFirst())
                return circles.contains { $0.localizedStandardContains(tag) || $0.withoutSpaces.localizedStandardContains(tag) }
            }
            if word.matchesName(person.name) { return true }
            if word.initials != nil { return false }
            return word.matchesPhone(person.phone) || profile.contains(where: word.matches) ||
                circles.contains(where: word.matches) ||
                person.followUps.contains { word.matches($0.title) } ||
                person.memos.contains { word.matches($0.text) } ||
                person.memories.contains { event in
                    word.matches(event.title) || word.matches(event.details) || word.matches(event.place)
                }
        }
    }

    func matches(_ entry: JournalEntry) -> Bool {
        if let intent {
            // 메모 속 언급만으로 호불호를 단정하지 않는다. 첫 만남은 프로필과 같은 정보를 쓴다.
            guard intent.kind == .meeting, case .meeting = entry.content else { return false }
            return intent.matches(entry.person)
        }
        return words.allSatisfy { word in
            word.matchesName(entry.person.name) ||
                (word.initials == nil && (word.matches(entry.label) || word.matches(entry.text)))
        }
    }

    func containsAllWords(in text: String) -> Bool {
        // 한 사람의 메모 안에서만 검색할 때는 조사와 부정어를 포함한 표현을 그대로 찾는다.
        if intent != nil { return text.withoutSpaces.localizedStandardContains(words.map(\.value).joined()) }
        return words.allSatisfy { $0.matches(text) }
    }

    private struct Word {
        let value: String
        let initials: String?
        let digits: String?

        init(_ text: String) {
            value = text
            initials = isInitialQuery(text) ? text.initials : nil
            digits = RecordSearch.digits(in: text)
        }

        func matchesName(_ name: String) -> Bool {
            if let initials { return name.initials.contains(initials) }
            return matches(name)
        }

        func matches(_ text: String) -> Bool {
            guard !text.isEmpty else { return false }
            return text.localizedStandardContains(value) ||
                (text.contains(where: \.isWhitespace) && text.withoutSpaces.localizedStandardContains(value))
        }

        func matchesPhone(_ phone: String) -> Bool {
            guard let digits, !phone.isEmpty else { return false }
            let number = phone.filter(\.isNumber)
            return number.contains(digits) || (RecordSearch.digits(in: phone)?.contains(digits) == true)
        }
    }

    private static func digits(in text: String) -> String? {
        guard text.allSatisfy({ $0.isNumber || $0.isWhitespace || "+-().".contains($0) }) else { return nil }
        let digits = text.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }
        if text.hasPrefix("+82"), digits.count > 4 {
            let national = digits.dropFirst(2)
            return national.hasPrefix("0") ? String(national) : "0" + national
        }
        return digits
    }

    private static func isInitialQuery(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy {
            (0x1100...0x1112).contains($0.value) || hangulInitials.contains($0)
        }
    }
}

private let hangulInitials = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".unicodeScalars)

private extension String {
    var withoutSpaces: String { filter { !$0.isWhitespace } }

    var initials: String {
        var result = ""
        for scalar in precomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0xAC00...0xD7A3:
                // 현대 한글 한 초성에는 중성 21개와 종성 28개 조합이 있다.
                result.unicodeScalars.append(hangulInitials[Int(scalar.value - 0xAC00) / (21 * 28)])
            case 0x1100...0x1112:
                result.unicodeScalars.append(hangulInitials[Int(scalar.value - 0x1100)])
            default:
                if !scalar.properties.isWhitespace { result.unicodeScalars.append(scalar) }
            }
        }
        return result
    }
}

/// 인물 검색에만 적용할 좁은 범위의 한국어 표현. 인식하지 못하면 일반 단어 검색으로 남겨 둔다.
private struct ProfileIntent {
    enum Kind { case meeting, like, dislike }
    let kind: Kind
    let subject: String
    let relation: Relation?

    init?(_ query: String) {
        var phrase = query.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let endings: [(String, Relation?)] = [
            ("친한 친구", .closeFriend), ("친한친구", .closeFriend),
            ("친구", .friend), ("지인", .acquaintance), ("사람", nil), ("분", nil)
        ]
        let ending = endings.first { phrase.hasSuffix($0.0) }
        relation = ending?.1
        if let ending { phrase = String(phrase.dropLast(ending.0.count)).trimmed }

        if phrase.hasSuffix("만난") {
            kind = .meeting
            phrase = String(phrase.dropLast(2)).trimmed
            if phrase.hasSuffix("처음") { phrase = String(phrase.dropLast(2)).trimmed }
            if phrase.hasSuffix("에서") { phrase = String(phrase.dropLast(2)).trimmed }
        } else {
            // ‘안 좋아하는’과 ‘좋아하는’이 겹치므로 부정형부터 해석한다.
            let phrases: [(String, Kind)] = [
                ("안 좋아하는", .dislike), ("안좋아하는", .dislike),
                ("좋아하지 않는", .dislike), ("좋아하지않는", .dislike),
                ("싫어하는", .dislike), ("좋아하는", .like)
            ]
            guard let verb = phrases.first(where: { verb, _ in
                guard phrase.hasSuffix(verb) else { return false }
                if verb == "안 좋아하는", let previous = phrase.dropLast(verb.count).last {
                    return previous.isWhitespace || "을를은는".contains(previous)
                }
                return true
            }) else { return nil }
            kind = verb.1
            phrase = String(phrase.dropLast(verb.0.count)).trimmed
            let adverbs = [" 별로", " 전혀", " 가장", " 특히", " 정말", " 많이", " 잘"]
            if let adverb = adverbs.first(where: { phrase.hasSuffix($0) }) {
                phrase = String(phrase.dropLast(adverb.count))
            }
            // ‘가을’처럼 원래 단어가 조사로 끝나는 경우를 위해 앞 음절의 받침도 확인한다.
            if let particle = phrase.last, "을를은는".contains(particle), phrase.count > 1 {
                let stem = phrase.dropLast()
                if let previous = stem.unicodeScalars.last?.value {
                    let hangul = (0xAC00...0xD7A3).contains(previous)
                    if !hangul || ((previous - 0xAC00) % 28 != 0) == "을은".contains(particle) {
                        phrase = String(stem)
                    }
                }
            }
        }
        guard !phrase.isEmpty else { return nil }
        subject = phrase.withoutSpaces
    }

    func matches(_ person: Person) -> Bool {
        if let relation, person.relation != relation,
           !(relation == .friend && person.relation == .closeFriend) { return false }
        func contains(_ field: String) -> Bool { field.withoutSpaces.localizedStandardContains(subject) }
        switch kind {
        case .meeting:
            return contains(person.metPlace) || contains(person.metContext)
        case .like:
            return !contains(person.dislikes) && (contains(person.likes) || contains(person.hobbies))
        case .dislike:
            return contains(person.dislikes)
        }
    }
}
