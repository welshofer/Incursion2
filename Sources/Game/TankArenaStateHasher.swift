import Foundation

/// FNV-1a with explicit little-endian encoding, stable across processes and Macs.
/// This is a diagnostic checksum, not a security primitive.
struct TankArenaStateHasher {
    private var value: UInt64 = 14_695_981_039_346_656_037

    mutating func combine(_ word: UInt64) {
        for offset in stride(from: 0, to: 64, by: 8) {
            value = (value ^ ((word >> offset) & 0xff)) &* 1_099_511_628_211
        }
    }

    mutating func combine(_ number: Int) { combine(UInt64(bitPattern: Int64(number))) }
    mutating func combine(_ number: Double) { combine(number == 0 ? UInt64(0) : number.bitPattern) }
    mutating func combine(_ flag: Bool) { combine(flag ? UInt64(1) : UInt64(0)) }
    mutating func combine(_ number: Int?) {
        combine(number != nil)
        if let number { combine(number) }
    }
    func finalize() -> Int { Int(truncatingIfNeeded: value) }
}
