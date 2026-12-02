import Foundation

public enum KeyboardPage: String, CaseIterable { case alphabet, symbols, more, numeric, emoji }
public struct KeySpec: Equatable {
    public let value: String
    public let x: Double, y: Double, width: Double, height: Double
    public var center: StrokePoint { StrokePoint(x: x + width / 2, y: y + height / 2) }
}

/// Coordinates cover only the keys. Toolbar and iOS bottom inset are separate.
/// Ratios transcribed from the three supplied photographs, with perspective removed.
public enum ReferenceLayout {
    public static func keys(_ page: KeyboardPage) -> [KeySpec] {
        var keys: [KeySpec] = []
        func row(_ values: [String], _ y: Double, _ widths: [Double]? = nil, inset: Double = 0, height: Double = 0.2) {
            let ws = widths ?? Array(repeating: (1 - 2 * inset) / Double(values.count), count: values.count)
            var x = inset
            for (value, w) in zip(values, ws) {
                keys.append(KeySpec(value: value, x: x, y: y, width: w, height: height)); x += w
            }
        }
        if page == .numeric {
            for (i, symbol) in ["+", "-", "*", "/"].enumerated() {
                keys.append(KeySpec(value: symbol, x: 0, y: Double(i) * 0.20625, width: 0.14, height: 0.20625))
            }
            for (r, values) in [["1", "2", "3", "%"], ["4", "5", "6", "space"], ["7", "8", "9", "delete"]].enumerated() {
                var x = 0.14
                for (v, w) in zip(values, [0.24, 0.24, 0.24, 0.14]) {
                    keys.append(KeySpec(value: v, x: x, y: Double(r) * 0.275, width: w, height: 0.275)); x += w
                }
            }
            row(["ABC", ",", "!?#", "0", "=", ".", "return"], 0.825, [0.14, 0.10, 0.14, 0.24, 0.14, 0.10, 0.14], height: 0.175)
            return keys
        }
        if page == .emoji {
            row(["😀", "😂", "🥹", "😍", "🥰", "😎", "🤔", "😭", "😅", "🙏"], 0)
            row(["👍", "👎", "❤️", "🔥", "🎉", "💯", "✅", "🙌", "😴", "🥳"], 0.2)
            row(["😊", "🙂", "😉", "😋", "😤", "😱", "🤝", "💪", "✨", "🇮🇳"], 0.4)
            row(["😃", "😇", "🤩", "😘", "😢", "🤣", "🤗", "👀", "delete"], 0.6)
            row(["ABC", ",", "numeric", "space", ".", "return"], 0.8, [0.15, 0.10, 0.10, 0.40, 0.10, 0.15])
            return keys
        }
        if page == .alphabet {
            row(Array("1234567890").map(String.init), 0, height: 99.5/560)
            row(Array("qwertyuiop").map(String.init), 99.5/560, height: 110/560)
            row(Array("asdfghjkl").map(String.init), 209.5/560, inset: 0.05, height: 112.75/560)
            row(["shift"] + Array("zxcvbnm").map(String.init) + ["delete"], 322.25/560, [0.15] + Array(repeating: 0.10, count: 7) + [0.15], height: 116.75/560)
            row(["?123", ",", "emoji", "space", ".", "return"], 439/560, [0.15, 0.10, 0.10, 0.40, 0.10, 0.15], height: 121/560)
        } else {
            row(Array("1234567890").map(String.init), 0, height: 130/560)
            row(page == .symbols ? ["@", "#", "₹", "_", "&", "-", "+", "(", ")", "/"] : ["~", "`", "|", "•", "√", "π", "÷", "×", "¶", "∆"], 130/560, height: 150/560)
            row(page == .symbols ? ["=\\<", "*", "\"", "'", ":", ";", "!", "?", "delete"] : ["?123", "£", "€", "$", "¢", "^", "°", "…", "delete"], 0.5, [0.15] + Array(repeating: 0.10, count: 7) + [0.15], height: 150/560)
            row(["ABC", ",", "numeric", "space", ".", "return"], 430/560, [0.15, 0.10, 0.10, 0.40, 0.10, 0.15], height: 130/560)
        }
        return keys
    }
    public static let letterCenters: [Character: StrokePoint] = Dictionary(uniqueKeysWithValues: keys(.alphabet).filter { $0.value.count == 1 && $0.value.first!.isLetter }.map { ($0.value.first!, $0.center) })
}

public struct StrokePoint: Equatable, Codable {
    public var x: Double, y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public func distance(to b: StrokePoint) -> Double { hypot(x - b.x, y - b.y) }
}

/// Every finger receives a ticket on touch down. Completed tickets drain in that order.
public struct OrderedInput<Value> {
    private var next = 0, head = 0
    private var completed: [Int: Value] = [:]
    private var cancelled = Set<Int>()
    public init() {}
    public mutating func begin() -> Int { defer { next += 1 }; return next }
    public mutating func finish(_ ticket: Int, value: Value) -> [Value] {
        completed[ticket] = value; return drain()
    }
    public mutating func cancel(_ ticket: Int) -> [Value] { cancelled.insert(ticket); return drain() }
    private mutating func drain() -> [Value] {
        var out: [Value] = []
        while head < next {
            if cancelled.remove(head) != nil { head += 1; continue }
            guard let v = completed.removeValue(forKey: head) else { break }
            out.append(v); head += 1
        }
        return out
    }
}
