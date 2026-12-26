import Foundation
import ImageIO

enum BackupFailure: LocalizedError, Equatable {
    case empty, tooLarge, damaged, unsupported, conflict, changed, unreadable
    case password, protection, unlock

    var errorDescription: String? {
        switch self {
        case .password: return "앞뒤 공백을 제외하고 12자 이상의 암호를 입력해 주세요. 최대 1,024바이트까지 사용할 수 있어요."
        case .protection: return "백업을 암호화할 수 없어요. 다시 시도해 주세요."
        case .unlock: return "암호가 맞지 않거나 파일이 손상됐어요. 암호와 백업 파일을 확인해 주세요."
        case .empty: return "백업할 사람이 없어요."
        case .tooLarge: return "한 번에 처리할 수 있는 크기를 넘었어요. 백업은 최대 64MB, 사진 한 장은 최대 8MB예요."
        case .damaged: return "백업 형식이나 기록에 문제가 있어요. 원본 파일을 다시 선택해 주세요."
        case .unsupported: return "지원하지 않는 백업 버전이에요. 또봐를 업데이트한 뒤 다시 시도해 주세요."
        case .conflict: return "기존 기록과 식별자가 겹쳐 복원하지 않았어요."
        case .changed: return "미리보기 후 기존 기록이 달라졌어요. 파일을 다시 열어 주세요."
        case .unreadable: return "파일을 읽지 못했어요. 다운로드 상태와 접근 권한을 확인해 주세요."
        }
    }
}

/// Each child belongs to exactly one profile. No external files or remote image URLs.
struct BackupArchive: Codable, Sendable {
    static let maxBytes = 64 * 1024 * 1024
    static let maxImageBytes = 8 * 1024 * 1024
    static let signature = "ttobwa.personal-backup"
    static let currentVersion = 2

    let format: String
    let version: Int
    let exportedAt: Date
    let people: [Profile]

    struct Profile: Codable, Sendable {
        let id: UUID
        let name, relation: String
        let isFavorite: Bool
        let circles: [String]?
        let photo: Data?
        let organization, occupation, metPlace, metContext: String
        let metDate, birthday: Date?
        let mbti, likes, dislikes, hobbies, traits, instagram, phone: String
        let createdAt, updatedAt: Date
        let memos: [Note]
        let memories: [Event]
        let followUps: [Plan]?
    }

    struct Plan: Codable, Sendable {
        let id: UUID
        let title: String
        let dueAt: Date
        let completedAt: Date?
    }

    struct Note: Codable, Sendable {
        let id: UUID
        let text: String
        let isPinned: Bool
        let createdAt, updatedAt: Date
    }

    struct Event: Codable, Sendable {
        let id: UUID
        let title: String
        let date: Date
        let place, details: String
        let photo: Data?
        let createdAt, updatedAt: Date
    }

    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.maxBytes else { throw BackupFailure.tooLarge }
        return data
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maxBytes else { throw BackupFailure.tooLarge }
        struct Header: Decodable {
            let format: String
            let version: Int
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data),
              header.format == signature else { throw BackupFailure.damaged }
        guard (1...currentVersion).contains(header.version) else { throw BackupFailure.unsupported }
        guard let archive = try? decoder.decode(Self.self, from: data) else { throw BackupFailure.damaged }
        try archive.validate()
        return archive
    }

    private func validate() throws {
        guard !people.isEmpty else { throw BackupFailure.empty }
        var ids: Set<UUID> = []
        func check(_ id: UUID, _ required: String, _ dates: Date?...) throws {
            guard !required.trimmed.isEmpty, ids.insert(id).inserted,
                  dates.compactMap({ $0 }).allSatisfy({ (Date.distantPast...Date.distantFuture).contains($0) })
            else { throw BackupFailure.damaged }
        }

        for profile in people {
            guard Relation(rawValue: profile.relation) != nil else { throw BackupFailure.damaged }
            try check(profile.id, profile.name, profile.createdAt, profile.updatedAt,
                      profile.metDate, profile.birthday, exportedAt)
            try Self.checkImage(profile.photo)
            for memo in profile.memos {
                try check(memo.id, memo.text, memo.createdAt, memo.updatedAt)
            }
            if version >= 2 && profile.followUps == nil { throw BackupFailure.damaged }
            for plan in profile.followUps ?? [] {
                try check(plan.id, plan.title, plan.dueAt, plan.completedAt)
            }
            for event in profile.memories {
                try check(event.id, event.title, event.createdAt, event.updatedAt, event.date)
                try Self.checkImage(event.photo)
            }
        }
    }

    private static func checkImage(_ data: Data?) throws {
        guard let data else { return }
        guard data.count <= maxImageBytes else { throw BackupFailure.tooLarge }
        guard let image = CGImageSourceCreateWithData(data as CFData, nil),
              let kind = CGImageSourceGetType(image) as String?,
              ["public.jpeg", "public.png"].contains(kind),
              CGImageSourceGetCount(image) == 1,
              let info = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              (1...4096).contains(width), (1...4096).contains(height)
        else { throw BackupFailure.damaged }
    }

    static func readFile(from url: URL) throws -> Data {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        var error: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { file in
            result = Result { try readBytes(of: file) }
        }
        guard let result, error == nil else { throw BackupFailure.unreadable }
        return try result.get()
    }

    static func readContents(of file: URL) throws -> Self {
        try decode(readBytes(of: file, limit: maxBytes))
    }

    static func readBytes(of file: URL, limit: Int = SecureBackup.maxFileBytes) throws -> Data {
        let metadata = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard metadata.isRegularFile == true else { throw BackupFailure.unreadable }
        if let size = metadata.fileSize, size > limit { throw BackupFailure.tooLarge }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        // Bound reads even if the provider omits or changes the reported file size.
        var data = Data()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            guard data.count + chunk.count <= limit else { throw BackupFailure.tooLarge }
            data.append(chunk)
        }
        return data
    }
}
