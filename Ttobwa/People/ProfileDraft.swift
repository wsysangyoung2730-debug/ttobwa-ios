import Foundation

/// Keep edits local until the user saves, including fields in collapsed sections.
struct ProfileDraft: Equatable {
    var name = ""
    var relation: Relation
    var isFavorite = false
    var photo: Data?
    var circles: [String] = []
    var organization = ""
    var occupation = ""
    var metPlace = ""
    var metContext = ""
    var metDate: Date?
    var birthday: Date?
    var mbti = ""
    var likes = ""
    var dislikes = ""
    var hobbies = ""
    var traits = ""
    var instagram = ""
    var phone = ""
    var quickMemo = ""

    init(person: Person?, initialRelation: Relation = .acquaintance) {
        relation = person?.relation ?? initialRelation
        guard let person else { return }
        name = person.name
        isFavorite = person.isFavorite
        photo = person.photo
        circles = person.circles
        organization = person.organization
        occupation = person.occupation
        metPlace = person.metPlace
        metContext = person.metContext
        metDate = person.metDate
        birthday = person.birthday
        mbti = person.mbti
        likes = person.likes
        dislikes = person.dislikes
        hobbies = person.hobbies
        traits = person.traits
        instagram = person.instagram
        phone = person.phone
    }

    var hasDetails: Bool { birthday != nil || !mbti.isEmpty || !hobbies.isEmpty }
    var hasPreferences: Bool { !likes.isEmpty || !dislikes.isEmpty || !traits.isEmpty }
    var hasContacts: Bool { !instagram.isEmpty || !phone.isEmpty }
    var invalidHandle: Bool { !instagram.trimmed.isEmpty && ProfileContact.handle(instagram) == nil }
    var invalidPhone: Bool { !phone.trimmed.isEmpty && ProfileContact.phoneURL(phone) == nil }
    var canSave: Bool { !name.trimmed.isEmpty && !invalidHandle && !invalidPhone }

    func apply(to person: Person) {
        person.name = name.trimmed
        person.relation = relation
        person.isFavorite = isFavorite
        person.photo = photo
        person.circles = circles
        person.organization = organization.trimmed
        person.occupation = occupation.trimmed
        person.metPlace = metPlace.trimmed
        person.metContext = metContext.trimmed
        person.metDate = metDate.map {
            Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: $0) ?? $0
        }
        person.birthday = birthday
        person.mbti = mbti.trimmed.uppercased()
        person.likes = likes.trimmed
        person.dislikes = dislikes.trimmed
        person.hobbies = hobbies.trimmed
        person.traits = traits.trimmed
        person.instagram = ProfileContact.handle(instagram) ?? ""
        person.phone = phone.trimmed
        person.updatedAt = Date()
    }
}

enum ProfileContact {
    /// Store just the username. Never forward pasted sharing parameters or arbitrary schemes.
    static func handle(_ input: String) -> String? {
        var value = input.trimmed
        if value.hasPrefix("@") {
            value.removeFirst()
        } else if let url = URLComponents(string: value),
                  url.scheme?.lowercased() == "https",
                  let host = url.host?.lowercased(),
                  ["instagram.com", "www.instagram.com"].contains(host),
                  url.port == nil, url.user == nil, url.password == nil {
            let path = url.path.split(separator: "/")
            guard path.count == 1 else { return nil }
            value = String(path[0])
        }
        guard (1...30).contains(value.utf8.count), !value.contains(".."),
              !value.hasPrefix("."), !value.hasSuffix("."),
              value.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") })
        else { return nil }
        return value
    }

    static func instagramURL(_ input: String) -> URL? {
        guard let name = handle(input) else { return nil }
        return URL(string: "https://www.instagram.com/\(name)/")
    }

    static func phoneURL(_ input: String) -> URL? {
        let value = input.trimmed
        let hasCountryCode = value.hasPrefix("+")
        let digits = value.dropFirst(hasCountryCode ? 1 : 0).filter { !" ()-".contains($0) }
        guard (3...15).contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        return URL(string: "tel:" + (hasCountryCode ? "+" : "") + digits)
    }
}

/// A leap-year anchor makes February 29 selectable without asking for the birth year.
enum MonthDay {
    static let calendar = Calendar(identifier: .gregorian)

    static func month(of date: Date) -> Int { calendar.component(.month, from: date) }
    static func day(of date: Date) -> Int { calendar.component(.day, from: date) }

    static func date(month: Int, day: Int) -> Date? {
        let clamped = min(day, lastDay(in: month))
        return calendar.date(from: DateComponents(year: 2000, month: month, day: clamped, hour: 12))
    }

    static func lastDay(in month: Int) -> Int {
        switch month {
        case 2: return 29
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }
}
