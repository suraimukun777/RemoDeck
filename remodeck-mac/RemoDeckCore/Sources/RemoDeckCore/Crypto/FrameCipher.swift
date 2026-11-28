import Foundation
import CryptoKit

public enum FrameError: Error, Equatable {
    case tooLarge
    case tooShort
    /// Counter is not exactly the next expected one (replay, reorder or gap). The caller must close.
    case replay
    case authenticationFailed
    /// The send counter reached 2^64 - 1; nothing more may be sent on this connection.
    case counterExhausted
}

/// PROTOCOL.md §5: counter(8, BE) || ChaCha20-Poly1305 ciphertext || tag(16), nonce = 0x00000000 || counter, no AAD.
public final class FrameCipher {
    public static let maxFrameBytes = 65_536
    static let counterBytes = 8
    static let tagBytes = 16
    public static let maxPlaintextBytes = maxFrameBytes - counterBytes - tagBytes   // 65_512

    private let sendKey: SymmetricKey
    private let receiveKey: SymmetricKey
    private var sendCounter: UInt64 = 0
    private var receiveCounter: UInt64 = 0
    private let lock = NSLock()

    public init(sendKey: SymmetricKey, receiveKey: SymmetricKey) {
        self.sendKey = sendKey
        self.receiveKey = receiveKey
    }

    private static func counterData(_ c: UInt64) -> Data {
        var be = c.bigEndian
        return Data(bytes: &be, count: 8)
    }

    private static func nonce(_ counter: Data) throws -> ChaChaPoly.Nonce {
        try ChaChaPoly.Nonce(data: Data(count: 4) + counter)
    }

    public func seal(_ plaintext: Data) throws -> Data {
        guard plaintext.count <= Self.maxPlaintextBytes else { throw FrameError.tooLarge }
        lock.lock(); defer { lock.unlock() }
        guard sendCounter != UInt64.max else { throw FrameError.counterExhausted }
        let counter = Self.counterData(sendCounter)
        let box = try ChaChaPoly.seal(plaintext, using: sendKey, nonce: try Self.nonce(counter))
        sendCounter += 1
        return counter + box.ciphertext + box.tag
    }

    public func open(_ frame: Data) throws -> Data {
        guard frame.count <= Self.maxFrameBytes else { throw FrameError.tooLarge }
        guard frame.count >= Self.counterBytes + Self.tagBytes else { throw FrameError.tooShort }
        lock.lock(); defer { lock.unlock() }
        let bytes = [UInt8](frame)
        let counterRaw = Data(bytes[0..<Self.counterBytes])
        let counter = bytes[0..<Self.counterBytes].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard counter == receiveCounter, receiveCounter != UInt64.max else { throw FrameError.replay }
        let ciphertext = Data(bytes[Self.counterBytes..<(bytes.count - Self.tagBytes)])
        let tag = Data(bytes[(bytes.count - Self.tagBytes)...])
        do {
            let box = try ChaChaPoly.SealedBox(nonce: try Self.nonce(counterRaw), ciphertext: ciphertext, tag: tag)
            let pt = try ChaChaPoly.open(box, using: receiveKey)
            receiveCounter += 1
            return pt
        } catch {
            throw FrameError.authenticationFailed
        }
    }
}
