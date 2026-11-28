import Foundation
import CryptoKit

public struct SessionKeys {
    public let initiatorToResponder: SymmetricKey
    public let responderToInitiator: SymmetricKey
    public let sas: String
}

public enum HandshakeError: Error, Equatable {
    case zeroSharedSecret
}

public enum Handshake {
    static let salt = Data("RemoDeck/v1".utf8)

    /// PROTOCOL.md §4.5. Works for either role; the initiator's public keys
    /// (needed for `th`) are local keys for the initiator, remote keys for the responder.
    public static func derive(
        isInitiator: Bool,
        localStatic: Curve25519.KeyAgreement.PrivateKey,
        localEphemeral: Curve25519.KeyAgreement.PrivateKey,
        remoteStatic: Curve25519.KeyAgreement.PublicKey,
        remoteEphemeral: Curve25519.KeyAgreement.PublicKey,
        helloBytes: Data,
        helloAckBytes: Data
    ) throws -> SessionKeys {
        let ee: Data, es: Data, se: Data
        let sI: Data, eI: Data
        if isInitiator {
            ee = try dh(localEphemeral, remoteEphemeral)
            es = try dh(localEphemeral, remoteStatic)
            se = try dh(localStatic, remoteEphemeral)
            sI = localStatic.publicKey.rawRepresentation
            eI = localEphemeral.publicKey.rawRepresentation
        } else {
            ee = try dh(localEphemeral, remoteEphemeral)
            es = try dh(localStatic, remoteEphemeral)
            se = try dh(localEphemeral, remoteStatic)
            sI = remoteStatic.rawRepresentation
            eI = remoteEphemeral.rawRepresentation
        }
        let zero = Data(repeating: 0, count: 32)
        if ee == zero || es == zero || se == zero { throw HandshakeError.zeroSharedSecret }

        let ikm = SymmetricKey(data: ee + es + se)
        let th = Data(SHA256.hash(data: helloBytes + helloAckBytes + sI + eI))
        let okm = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm, salt: salt,
            info: Data("keys".utf8) + th, outputByteCount: 64)
        let okmData = okm.withUnsafeBytes { Data($0) }
        let sasKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm, salt: salt,
            info: Data("sas".utf8) + th, outputByteCount: 4)
        let sasRaw = sasKey.withUnsafeBytes { Data($0) }
        let n = sasRaw.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let sas = String(format: "%06u", n % 1_000_000)
        return SessionKeys(
            initiatorToResponder: SymmetricKey(data: okmData.prefix(32)),
            responderToInitiator: SymmetricKey(data: okmData.suffix(32)),
            sas: sas)
    }

    private static func dh(_ priv: Curve25519.KeyAgreement.PrivateKey,
                           _ pub: Curve25519.KeyAgreement.PublicKey) throws -> Data {
        do {
            let s = try priv.sharedSecretFromKeyAgreement(with: pub)
            return s.withUnsafeBytes { Data($0) }
        } catch {
            // CryptoKit rejects low-order points (all-zero result).
            throw HandshakeError.zeroSharedSecret
        }
    }

    /// hex(SHA-256(s.pub)[0..8])
    public static func macId(staticPublicKey: Curve25519.KeyAgreement.PublicKey) -> String {
        SHA256.hash(data: staticPublicKey.rawRepresentation).prefix(8)
            .map { String(format: "%02x", $0) }.joined()
    }

    /// SHA-256(s_i.pub || e_i.pub)
    public static func commitment(staticPublicKey: Curve25519.KeyAgreement.PublicKey,
                                  ephemeralPublicKey: Curve25519.KeyAgreement.PublicKey) -> Data {
        Data(SHA256.hash(data: staticPublicKey.rawRepresentation + ephemeralPublicKey.rawRepresentation))
    }

    /// §3.1: 32 bytes, top bit clear, and u < 2^255 - 19.
    public static func isCanonical(_ raw: Data) -> Bool {
        let b = [UInt8](raw)
        guard b.count == 32 else { return false }
        if b[31] & 0x80 != 0 { return false }
        if b[31] == 0x7f && b[1...30].allSatisfy({ $0 == 0xff }) && b[0] >= 0xed { return false }
        return true
    }
}
