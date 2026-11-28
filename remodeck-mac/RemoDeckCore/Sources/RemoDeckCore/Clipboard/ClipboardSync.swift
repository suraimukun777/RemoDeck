import Foundation

/// Echo suppression for clipboard sync (PROTOCOL.md §6). Not thread-safe: call from one queue.
/// Never logs or stores anything beyond the last text the phone wrote.
public final class ClipboardSync {
    private var lastRemote: String?

    public init() {}

    /// The Mac pasteboard changed to `text`. Returns what to send to the iPhone, or nil when the change
    /// is our own write from the phone, or the message cannot fit one frame (never truncated).
    public func localChanged(text: String) -> String? {
        if let r = lastRemote {
            lastRemote = nil
            if r == text { return nil }
        }
        return Self.fits(text) ? text : nil
    }

    /// The iPhone sent `text`: returns what to write to the Mac pasteboard and remembers it so the
    /// resulting pasteboard change is not sent back.
    public func remoteReceived(text: String) -> String {
        lastRemote = text
        return text
    }

    public func reset() { lastRemote = nil }

    /// True when the encoded `clipboard_sync` message fits one encrypted frame (§5.1).
    public static func fits(_ text: String) -> Bool {
        MacMessage.clipboardSync(text).encode().count <= FrameCipher.maxPlaintextBytes
    }
}

/// Bound on frames queued towards a peer that may have stopped reading. Pure bookkeeping:
/// the transport calls `reserve` before each send and `completed` from the send completion.
public struct SendBacklog {
    public let maxBytes: Int
    public let maxMessages: Int
    public private(set) var bytes = 0
    public private(set) var messages = 0

    public init(maxBytes: Int = 1_048_576, maxMessages: Int = 256) {
        self.maxBytes = maxBytes
        self.maxMessages = maxMessages
    }

    /// False when sending this frame would exceed a cap; the caller must then drop the connection.
    public mutating func reserve(_ size: Int) -> Bool {
        guard messages + 1 <= maxMessages, bytes + size <= maxBytes else { return false }
        messages += 1; bytes += size
        return true
    }

    public mutating func completed(_ size: Int) {
        messages = max(0, messages - 1); bytes = max(0, bytes - size)
    }
}
