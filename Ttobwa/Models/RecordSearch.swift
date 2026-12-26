import Foundation

/// 검색어는 목록을 순회하기 전에 한 번만 분리한다. 각 단어는 서로 다른 필드에 있어도 된다.
struct RecordSearch {
    private let words: [Word]

    init(_ query: String) {
        let text = query.precomposedStringWithCanonicalMapping.trimmed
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
        guard !words.isEmpty else { return true }
        let profile = [person.organization, person.occupation, person.metPlace, person.metContext,
                       person.mbti, person.likes, person.dislikes, person.hobbies, person.traits,
                       person.instagram, person.relation.rawValue]
        return words.allSatisfy { word in
            if word.matchesName(person.name) { return true }
            if word.initials != nil { return false }
            return word.matchesPhone(person.phone) || profile.contains(where: word.matches) ||
                person.memos.contains { word.matches($0.text) } ||
                person.memories.contains { event in
                    word.matches(event.title) || word.matches(event.details) || word.matches(event.place)
                }
        }
    }

    func matches(_ entry: JournalEntry) -> Bool {
        words.allSatisfy { word in
            word.matchesName(entry.person.name) ||
                (word.initials == nil && (word.matches(entry.label) || word.matches(entry.text)))
        }
    }

    func containsAllWords(in text: String) -> Bool {
        words.allSatisfy { $0.matches(text) }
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
