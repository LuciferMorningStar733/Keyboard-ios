import Foundation
import CryptoKit

/// Independent compact implementation of symmetric-delete candidate lookup.
/// The bundled index is generated deterministically from the pinned lexicon.
struct DeleteIndex {
    private let data: Data
    private let count: Int
    init?(data: Data, lexicon: String) {
        guard data.count >= 44, String(data: data.prefix(8), encoding: .ascii) == "RKSYM001",
              Data(data[8..<40]) == Data(SHA256.hash(data: Data(lexicon.utf8))) else { return nil }
        let n = data.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 40, as: UInt32.self))) }
        guard n >= 0, data.count == 44 + n * 12 else { return nil }
        self.data = data; count = n
    }
    private static func hash(_ bytes: [UInt8]) -> UInt64 {
        bytes.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }
    func candidates(_ word: String) -> Set<Int> {
        let original = Array(word.utf8.prefix(7))
        guard original.count >= 3 else { return [] }
        var all: Set<[UInt8]> = [original], level: Set<[UInt8]> = [original]
        for _ in 0..<2 {
            var next = Set<[UInt8]>()
            for bytes in level {
                for i in bytes.indices { var copy = bytes; copy.remove(at: i); if !copy.isEmpty { next.insert(copy) } }
            }
            all.formUnion(next); level = next
        }
        return data.withUnsafeBytes { raw in
            var ids = Set<Int>()
            for bytes in all {
                let h = Self.hash(bytes)
                var lo = 0, hi = count
                while lo < hi {
                    let mid = (lo + hi) / 2
                    let value = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: 44 + mid * 12, as: UInt64.self))
                    if value < h { lo = mid + 1 } else { hi = mid }
                }
                while lo < count {
                    let value = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: 44 + lo * 12, as: UInt64.self))
                    guard value == h else { break }
                    ids.insert(Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 52 + lo * 12, as: UInt32.self))))
                    lo += 1
                }
            }
            return ids
        }
    }
    static func distance(_ a: String, _ b: String, limit: Int = 2) -> Int {
        let a = Array(a.utf8), b = Array(b.utf8)
        guard abs(a.count - b.count) <= limit else { return limit + 1 }
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count), previous2 = previous
        for i in 1...a.count {
            var row = Array(repeating: limit + 1, count: b.count + 1); row[0] = i
            for j in max(1, i - limit)...min(b.count, i + limit) {
                row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] { row[j] = min(row[j], previous2[j - 2] + 1) }
            }
            previous2 = previous; previous = row
        }
        return previous[b.count]
    }
}
