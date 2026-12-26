import CommonCrypto
import CryptoKit
import Foundation
import Security

/// Version 1 authenticates the header (signature, version, random salt) alongside the JSON.
/// The remaining bytes are CryptoKit's nonce, ciphertext and authentication tag.
struct SecureBackup: Sendable {
    private static let magic = Data("TTOBWA".utf8)
    private static let version: UInt8 = 1
    private static let saltSize = 16
    private static let headerSize = magic.count + 1 + saltSize
    static let maxFileBytes = BackupArchive.maxBytes + headerSize + 12 + 16
    static let minimumLength = 12

    private let file: Data

    static func canCreate(password: String) -> Bool {
        password.trimmed.count >= minimumLength && canUnlock(password: password)
    }

    static func canUnlock(password: String) -> Bool {
        !password.isEmpty && password.precomposedStringWithCanonicalMapping.utf8.count <= 1024
    }

    /// Only a nonmatching signature may continue along the legacy JSON import path.
    init?(detecting data: Data) throws {
        guard data.count <= Self.maxFileBytes else { throw BackupFailure.tooLarge }
        guard data.starts(with: Self.magic) else { return nil }
        guard let version = data.dropFirst(Self.magic.count).first else { throw BackupFailure.damaged }
        guard version == Self.version else { throw BackupFailure.unsupported }
        guard data.count > Self.headerSize + 12 + 16 else { throw BackupFailure.damaged }
        file = data
    }

    static func seal(_ archive: Data, password: String) throws -> Data {
        guard archive.count <= BackupArchive.maxBytes else { throw BackupFailure.tooLarge }
        guard !archive.isEmpty else { throw BackupFailure.damaged }
        guard canCreate(password: password) else { throw BackupFailure.password }
        var salt = [UInt8](repeating: 0, count: saltSize)
        guard SecRandomCopyBytes(kSecRandomDefault, saltSize, &salt) == errSecSuccess else {
            throw BackupFailure.protection
        }
        var header = magic
        header.append(version)
        header.append(contentsOf: salt)
        let key = try derive(password, salt: salt)
        guard let sealed = try AES.GCM.seal(archive, using: key, authenticating: header).combined else {
            throw BackupFailure.protection
        }
        return header + sealed
    }

    func open(password: String) throws -> BackupArchive {
        guard Self.canUnlock(password: password) else { throw BackupFailure.unlock }
        let header = file.prefix(Self.headerSize)
        let salt = Array(header.suffix(Self.saltSize))
        let key = try Self.derive(password, salt: salt)
        let box = try AES.GCM.SealedBox(combined: file.dropFirst(Self.headerSize))
        guard let json = try? AES.GCM.open(box, using: key, authenticating: header) else {
            throw BackupFailure.unlock
        }
        return try BackupArchive.decode(json)
    }

    // The iteration count is fixed by the format version, never read from an untrusted file.
    private static func derive(_ password: String, salt: [UInt8]) throws -> SymmetricKey {
        let normalized = password.precomposedStringWithCanonicalMapping
        var key = Data(count: 32)
        defer { key.resetBytes(in: 0..<key.count) }
        let status = key.withUnsafeMutableBytes { bytes in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), normalized, normalized.utf8.count, salt, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
                bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count
            )
        }
        guard status == kCCSuccess else { throw BackupFailure.protection }
        return SymmetricKey(data: key)
    }
}
