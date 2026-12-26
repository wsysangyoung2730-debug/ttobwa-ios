import Foundation

/// Transient values from one selection. Never retain the system contact or its identifier.
struct ContactSelection {
    let name: String
    let organization: String
    let phones: [String]
    let birthday: Date?
    let skippedBirthday: Bool

    init(name: String, organization: String, phones: [String], birthday: DateComponents?,
         hasAlternateBirthday: Bool = false) {
        self.name = name.trimmed
        self.organization = organization.trimmed
        var seen = Set<String>()
        self.phones = phones.map { phone in
            phone.replacingOccurrences(of: "\u{00a0}", with: " ")
                .replacingOccurrences(of: "\u{202f}", with: " ")
                .replacingOccurrences(of: "\u{2011}", with: "-").trimmed
        }.filter {
            guard let key = ProfileContact.phoneKey($0) else { return false }
            return seen.insert(key).inserted
        }
        if let birthday, birthday.calendar == nil || birthday.calendar?.identifier == .gregorian,
           birthday.isLeapMonth != true,
           let month = birthday.month, (1...12).contains(month),
           let day = birthday.day, (1...MonthDay.lastDay(in: month)).contains(day) {
            self.birthday = MonthDay.date(month: month, day: day)
        } else {
            self.birthday = nil
        }
        skippedBirthday = self.birthday == nil && (birthday != nil || hasAlternateBirthday)
    }
}

extension ProfileContact {
    static func phoneKey(_ value: String) -> String? {
        guard let number = phoneURL(value)?.absoluteString.dropFirst("tel:".count) else { return nil }
        if number.hasPrefix("+82") && number.count > 4 {
            let national = number.dropFirst(3)
            return national.hasPrefix("0") ? String(national) : "0" + national
        }
        return String(number)
    }
}

extension ProfileDraft {
    /// A nil selection means the user cancelled. No persistent model changes here.
    @discardableResult
    mutating func fillFromContact(_ selection: ContactSelection?) -> [String] {
        guard let selection else { return [] }
        var added: [String] = []
        if name.trimmed.isEmpty && !selection.name.isEmpty {
            name = selection.name
            added.append("이름")
        }
        if organization.trimmed.isEmpty && !selection.organization.isEmpty {
            organization = selection.organization
            added.append("소속")
        }
        if phone.trimmed.isEmpty, let number = selection.phones.first {
            phone = number
            added.append("전화번호")
        }
        if birthday == nil, let date = selection.birthday {
            birthday = date
            added.append("생일")
        }
        return added
    }

    func duplicates(_ candidate: Person) -> Bool {
        let normalized = name.trimmed.filter { !$0.isWhitespace }.lowercased()
        if !normalized.isEmpty, normalized == candidate.name.filter({ !$0.isWhitespace }).lowercased() { return true }
        guard let key = ProfileContact.phoneKey(phone) else { return false }
        return key == ProfileContact.phoneKey(candidate.phone)
    }
}
