import Foundation

struct AnniversaryDigest {
    struct Birthday: Identifiable {
        let person: Person
        let date: Date
        let daysAway: Int
        let observedEarly: Bool

        var id: UUID { person.id }
    }

    struct Recollection: Identifiable {
        enum ID: Hashable {
            case firstMeeting(UUID)
            case memory(UUID)
        }

        let id: ID
        let person: Person
        let title: String
        let yearsAgo: Int
    }

    let birthdays: [Birthday]
    let recollections: [Recollection]

    init(people: [Person], today: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: today)
        let currentYear = calendar.component(.year, from: start)
        let todayKey = calendar.dateComponents([.month, .day], from: start)

        // 달력의 날짜를 한 칸씩 이동하면 연말과 일광 절약 시간 전환에도 같은 기준이 적용된다.
        var upcoming: [DateComponents: (distance: Int, early: Bool)] = [:]
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let key = calendar.dateComponents([.month, .day], from: day)
            upcoming[key] = (offset, false)
            if key.month == 2, key.day == 28, calendar.range(of: .day, in: .month, for: day)?.count == 28 {
                // 평년에는 2월 29일생도 하루 일찍 보여 주되 실제 생일은 유지한다.
                var leapBirthday = key
                leapBirthday.day = 29
                upcoming[leapBirthday] = (offset, true)
            }
        }

        func yearsAgo(_ date: Date) -> Int? {
            guard calendar.dateComponents([.month, .day], from: date) == todayKey else { return nil }
            let years = currentYear - calendar.component(.year, from: date)
            return years > 0 ? years : nil
        }

        var birthdays: [Birthday] = []
        var memories: [Recollection] = []
        for person in people {
            if let date = person.birthday,
               let match = upcoming[calendar.dateComponents([.month, .day], from: date)] {
                birthdays.append(Birthday(person: person, date: date,
                                          daysAway: match.distance, observedEarly: match.early))
            }
            if let date = person.metDate, let years = yearsAgo(date) {
                let place = person.metPlace.trimmed
                let title = place.isEmpty ? "첫 만남" : "첫 만남 · \(place)"
                memories.append(Recollection(id: .firstMeeting(person.id), person: person,
                                             title: title, yearsAgo: years))
            }
            for event in person.memories {
                if let years = yearsAgo(event.date) {
                    memories.append(Recollection(id: .memory(event.id), person: person,
                                                 title: event.title, yearsAgo: years))
                }
            }
        }

        self.birthdays = birthdays.sorted { left, right in
            if left.daysAway != right.daysAway { return left.daysAway < right.daysAway }
            if left.observedEarly != right.observedEarly { return !left.observedEarly }
            return left.person.name.localizedStandardCompare(right.person.name) == .orderedAscending
        }
        self.recollections = memories.sorted { left, right in
            if left.yearsAgo != right.yearsAgo { return left.yearsAgo < right.yearsAgo }
            if left.person.name != right.person.name {
                return left.person.name.localizedStandardCompare(right.person.name) == .orderedAscending
            }
            return left.title.localizedStandardCompare(right.title) == .orderedAscending
        }
    }
}
