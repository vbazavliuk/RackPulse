import CryptoKit
import Foundation

public struct GeneratedSSHKeyPair: Equatable, Sendable {
    public let publicKeyAuthorized: String
    public let privateKeyBase64: String
    public let fingerprintSHA256: String

    public init(publicKeyAuthorized: String, privateKeyBase64: String, fingerprintSHA256: String) {
        self.publicKeyAuthorized = publicKeyAuthorized
        self.privateKeyBase64 = privateKeyBase64
        self.fingerprintSHA256 = fingerprintSHA256
    }
}

public enum SSHKeyGenerator {
    /// Generates an Ed25519 key pair and formats the public key in OpenSSH `authorized_keys` format.
    public static func generateEd25519(comment: String = "rackpulse") -> GeneratedSSHKeyPair {
        let privateKey = Curve25519.Signing.PrivateKey()
        let rawPublic = privateKey.publicKey.rawRepresentation

        let keyType = Data("ssh-ed25519".utf8)
        var wire = Data()
        wire.appendSSHString(keyType)
        wire.appendSSHString(rawPublic)

        let publicLine = "ssh-ed25519 \(wire.base64EncodedString()) \(comment)"
        let digest = SHA256.hash(data: wire)
        let fingerprint = "SHA256:\(Data(digest).base64EncodedString().replacingOccurrences(of: "=", with: ""))"

        return GeneratedSSHKeyPair(
            publicKeyAuthorized: publicLine,
            privateKeyBase64: privateKey.rawRepresentation.base64EncodedString(),
            fingerprintSHA256: fingerprint
        )
    }
}

private extension Data {
    mutating func appendSSHString(_ payload: Data) {
        var length = UInt32(payload.count).bigEndian
        Swift.withUnsafeBytes(of: &length) { append(contentsOf: $0) }
        append(payload)
    }
}
