import Foundation

// Shared with the desktop controller; UIKit-independent for protocol checks.
enum VISCA {
    static let reset: [UInt8] = [2, 0, 0, 1, 0, 0, 0, 0, 1]
    static let panStop = move(x: 0, y: 0, speed: 1)
    static let zoomStop = zoom(direction: 0, speed: 0)
    static func move(x: Int, y: Int, speed: Int) -> [UInt8] {
        let s = min(24, max(1, speed))
        return [0x81, 1, 6, 1, UInt8(s), UInt8(min(s, 23)), x < 0 ? 1 : x > 0 ? 2 : 3, y < 0 ? 1 : y > 0 ? 2 : 3, 0xff]
    }
    static func zoom(direction: Int, speed: Int) -> [UInt8] {
        [0x81, 1, 4, 7, direction == 0 ? 0 : UInt8((direction > 0 ? 0x20 : 0x30) + min(7, max(0, speed))), 0xff]
    }
    static func preset(_ index: Int, save: Bool) -> [UInt8] {
        precondition((0..<6).contains(index))
        return [0x81, 1, 4, 0x3f, save ? 1 : 2, UInt8(index), 0xff]
    }
    static func packet(_ payload: [UInt8], sequence: UInt32) -> [UInt8] {
        [1, 0, UInt8(payload.count >> 8), UInt8(payload.count & 255), UInt8(truncatingIfNeeded: sequence >> 24), UInt8(truncatingIfNeeded: sequence >> 16), UInt8(truncatingIfNeeded: sequence >> 8), UInt8(truncatingIfNeeded: sequence)] + payload
    }
    static func validHost(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        let n = parts.compactMap { part -> Int? in
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(part), (0...255).contains(value) else { return nil }; return value
        }
        guard n.count == 4, n[3] != 255 else { return false }
        return n[0] == 10 || (n[0] == 172 && (16...31).contains(n[1])) || (n[0] == 192 && n[1] == 168) || (n[0] == 169 && n[1] == 254)
    }
}
