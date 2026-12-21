import Darwin
import Foundation

public enum WakeOnLANError: Error, LocalizedError, Sendable {
    case invalidMACAddress
    case socketCreationFailed
    case sendFailed

    public var errorDescription: String? {
        switch self {
        case .invalidMACAddress: return "Invalid MAC address (expected AA:BB:CC:DD:EE:FF)."
        case .socketCreationFailed: return "Failed to create UDP broadcast socket."
        case .sendFailed: return "Failed to broadcast Wake-on-LAN magic packet."
        }
    }
}

public enum WakeOnLAN {
    /// Parses a MAC address like "AA:BB:CC:DD:EE:FF" or "AA-BB-CC-DD-EE-FF" into 6 bytes.
    public static func parseMAC(_ mac: String) -> [UInt8]? {
        let cleaned = mac
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: ":")
        let parts = cleaned.split(separator: ":")
        guard parts.count == 6 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard part.count == 2, let b = UInt8(part, radix: 16) else { return nil }
            bytes.append(b)
        }
        return bytes
    }

    /// Broadcasts a standard 102-byte Wake-on-LAN magic packet over UDP port 9.
    public static func wake(macAddress: String, broadcastHost: String = "255.255.255.255", port: UInt16 = 9) throws {
        guard let macBytes = parseMAC(macAddress) else {
            throw WakeOnLANError.invalidMACAddress
        }

        var packet = [UInt8](repeating: 0xFF, count: 6)
        for _ in 0..<16 {
            packet.append(contentsOf: macBytes)
        }

        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { throw WakeOnLANError.socketCreationFailed }
        defer { close(sock) }

        var broadcastEnable: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &broadcastEnable, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, broadcastHost, &addr.sin_addr)

        let sent = packet.withUnsafeBytes { buf in
            withUnsafePointer(to: &addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    sendto(sock, buf.baseAddress, buf.count, 0, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent == packet.count else {
            throw WakeOnLANError.sendFailed
        }
    }
}
