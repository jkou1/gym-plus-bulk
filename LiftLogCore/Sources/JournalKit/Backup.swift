import CommonCrypto
import CryptoKit
import Foundation

public enum Vault {
  static let header = Data("LiftLog1".utf8)
  static func key(_ password: String, salt: Data) throws -> SymmetricKey {
    var output = [UInt8](repeating: 0, count: 32)
    let result = password.withCString { chars in
      salt.withUnsafeBytes { buffer in
        CCKeyDerivationPBKDF(
          CCPBKDFAlgorithm(kCCPBKDF2), chars, password.utf8.count,
          buffer.bindMemory(to: UInt8.self).baseAddress, salt.count,
          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &output, 32)
      }
    }
    guard result == kCCSuccess else { throw CocoaError(.fileWriteUnknown) }
    return SymmetricKey(data: output)
  }

  public static func seal(_ journal: Journal, password: String) throws -> Data {
    var copy = journal
    copy.weights.removeAll(where: \.imported)
    copy.lastBackup = Date()
    let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
    let prefix = header + salt
    let encrypted = try AES.GCM.seal(
      JSONEncoder().encode(copy), using: key(password, salt: salt),
      authenticating: prefix)
    guard let combined = encrypted.combined else { throw CocoaError(.fileWriteUnknown) }
    return prefix + combined
  }

  public static func unseal(_ data: Data, password: String) throws -> Journal {
    let count = header.count + 16
    guard data.count > count + 28, data.starts(with: header) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let salt = Data(data.prefix(count).suffix(16))
    let box = try AES.GCM.SealedBox(combined: data.dropFirst(count))
    let plain = try AES.GCM.open(
      box, using: key(password, salt: salt), authenticating: data.prefix(count))
    let decoded = try JSONDecoder().decode(Journal.self, from: plain)
    guard decoded.valid else { throw CocoaError(.fileReadCorruptFile) }
    return decoded
  }
}
