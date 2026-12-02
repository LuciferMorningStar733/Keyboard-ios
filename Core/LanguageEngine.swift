import Foundation

public struct RankedWord: Equatable {
    public let word: String
    public let score: Double
}

/// Small immutable offline model. Edits are bounded to distance two with a compact delete index; platform
/// spelling guesses supplement this on a serial worker, never in touch callbacks.
public final class LanguageEngine {
    public let frequencies: [String: Int]
    private let sorted: [String]
    private let deleteIndex: DeleteIndex?
    private let context: [String: [RankedWord]]
    private let prefix: [String: [String]]
    private let endpoints: [String: [String]]
    private static let alphabet = Array("abcdefghijklmnopqrstuvwxyz")
    public static let fixes = ["teh":"the", "hte":"the", "adn":"and", "dont":"don't", "doesnt":"doesn't", "didnt":"didn't", "cant":"can't", "im":"I'm", "ive":"I've", "youre":"you're", "thier":"their", "recieve":"receive", "becuase":"because", "definately":"definitely", "tomorow":"tomorrow", "tommorow":"tomorrow", "plz":"please"]
    private let nextWords: [String: [String]] = ["how":["are", "is", "much"], "i":["am", "have", "will"], "thank":["you"], "see":["you"], "good":["morning", "night", "evening"], "are":["you", "we", "the"], "will":["be", "you", "have"], "please":["send", "let", "check"], "let":["me", "us"], "on":["the", "my", "a"], "in":["the", "a", "India"], "going":["to", "home", "out"], "see you":["soon", "tomorrow", "there"]]
    public init(text: String, deleteData: Data? = nil, bigrams: String = "", diagnostic: ((String) -> Void)? = nil) {
        diagnostic?("parse lexicon")
        var counts: [String: Int] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let n = Int(parts[1]), parts[0].count <= 24 else { continue }
            let w = String(parts[0]).lowercased()
            guard w.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == "'") }) else { continue }
            counts[w] = max(counts[w] ?? 0, n)
        }
        diagnostic?("lexicon parsed: \(counts.count) words")
        frequencies = counts
        deleteIndex = deleteData.flatMap { DeleteIndex(data: $0, lexicon: text) }
        diagnostic?("delete index validated")
        var contexts: [String: [RankedWord]] = [:]
        for line in bigrams.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 3, let count = Double(parts[2]) else { continue }
            contexts[String(parts[0]), default: []].append(RankedWord(word: String(parts[1]), score: count))
        }
        context = contexts.mapValues { $0.sorted { $0.score > $1.score } }
        diagnostic?("bigrams parsed")
        sorted = counts.keys.sorted { counts[$0]! == counts[$1]! ? $0 < $1 : counts[$0]! > counts[$1]! }
        diagnostic?("frequency ordering built")
        var p: [String: [String]] = [:], e: [String: [String]] = [:]
        for w in sorted {
            for length in 1...min(4, w.count) {
                let k = String(w.prefix(length))
                if (p[k]?.count ?? 0) < 16 { p[k, default: []].append(w) }
            }
            if w.count >= 2 { e["\(w.first!)\(w.last!)", default: []].append(w) }
        }
        prefix = p; endpoints = e
        diagnostic?("prefix and swipe tables ready")
    }
    public func suggestions(for input: String, previous: String = "") -> [String] {
        let w = input.lowercased()
        if w.isEmpty {
            return nextWords[previous.lowercased()] ?? context[previous.lowercased()]?.prefix(3).map(\.word) ?? ["I", "the", "you"]
        }
        var result: [String] = []
        if let fix = Self.fixes[w] { result.append(fix) }
        if frequencies[w] != nil { result.append(w) }
        let p = prefix[String(w.prefix(4))] ?? []
        result += p.filter { $0.hasPrefix(w) && $0 != w }.prefix(3)
        if result.count < 3 { result += edits(w, previous: previous).prefix(3).map(\.word) }
        var seen = Set<String>()
        return result.filter { seen.insert($0).inserted }.prefix(3).map { Self.matchCase($0, input) }
    }
    public func correction(for input: String, previous: String = "") -> String? {
        let w = input.lowercased()
        guard w.count >= 2, w.count <= 24, !input.allSatisfy({ !$0.isLetter || $0.isUppercase }) else { return nil }
        if let fix = Self.fixes[w] { return Self.matchCase(fix, input) }
        guard frequencies[w] == nil, w.allSatisfy({ $0.isLetter }) else { return nil }
        let ranked = edits(w, previous: previous)
        guard let best = ranked.first, (frequencies[best.word] ?? 0) > 10000 else { return nil }
        // Avoid aggressive changes when two plausible words are close.
        if ranked.count > 1 && best.score - ranked[1].score < 0.45 { return nil }
        return Self.matchCase(best.word, input)
    }
    private func edits(_ word: String, previous: String = "") -> [RankedWord] {
        let chars = Array(word)
        guard !chars.isEmpty, chars.count <= 24 else { return [] }
        var candidates: [String: Double] = [:]
        func add(_ c: [Character], cost: Double) {
            let s = String(c)
            if let count = frequencies[s], s != word { candidates[s] = max(candidates[s] ?? -100, log(Double(count) + 1) - cost) }
        }
        for i in 0..<chars.count {
            var c = chars; c.remove(at: i); add(c, cost: 1.6)
            for a in Self.alphabet where a != chars[i] {
                c = chars; c[i] = a
                let d = ReferenceLayout.letterCenters[a]?.distance(to: ReferenceLayout.letterCenters[chars[i]] ?? StrokePoint(x: 0.5, y: 0.4)) ?? 1
                add(c, cost: 1.4 + min(3, d * 8))
            }
            if i + 1 < chars.count { c = chars; c.swapAt(i, i + 1); add(c, cost: 0.8) }
        }
        for i in 0...chars.count { for a in Self.alphabet { var c = chars; c.insert(a, at: i); add(c, cost: 1.8) } }
        if let index = deleteIndex, word.count >= 3 {
            for id in index.candidates(word) where id < sorted.count {
                let candidate = sorted[id]
                let distance = DeleteIndex.distance(word, candidate)
                if distance <= 2, candidate != word {
                    candidates[candidate] = max(candidates[candidate] ?? -100, log(Double(frequencies[candidate] ?? 1) + 1) - Double(distance) * 2.8)
                }
            }
        }
        if let pairs = context[previous.lowercased()] {
            for pair in pairs where candidates[pair.word] != nil { candidates[pair.word, default: 0] += log(1 + pair.score) * 0.12 }
        }
        return candidates.map { RankedWord(word: $0.key, score: $0.value) }.sorted { $0.score == $1.score ? $0.word < $1.word : $0.score > $1.score }
    }
    public static func matchCase(_ candidate: String, _ source: String) -> String {
        if source.count > 1 && source.allSatisfy({ !$0.isLetter || $0.isUppercase }) { return candidate.uppercased() }
        if source.first?.isUppercase == true { return candidate.prefix(1).uppercased() + candidate.dropFirst() }
        return candidate
    }
    public static func currentWord(_ context: String) -> String {
        String(context.reversed().prefix { $0.isLetter || $0 == "'" }.reversed())
    }
    public static func resample(_ points: [StrokePoint], count: Int = 32) -> [StrokePoint] {
        guard let first = points.first else { return [] }
        guard points.count > 1 else { return Array(repeating: first, count: count) }
        var distances = [0.0]
        for i in 1..<points.count { distances.append(distances.last! + points[i].distance(to: points[i - 1])) }
        let total = distances.last!
        guard total > 0 else { return Array(repeating: first, count: count) }
        var out: [StrokePoint] = [], segment = 1
        for i in 0..<count {
            let target = total * Double(i) / Double(count - 1)
            while segment < distances.count - 1 && distances[segment] < target { segment += 1 }
            let span = distances[segment] - distances[segment - 1]
            let t = span > 0 ? (target - distances[segment - 1]) / span : 0
            let a = points[segment - 1], b = points[segment]
            out.append(StrokePoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
        }
        return out
    }
    public func swipe(_ path: [StrokePoint]) -> [String] {
        guard path.count >= 3, let start = path.first, let end = path.last else { return [] }
        let letters = ReferenceLayout.letterCenters
        let starts = letters.sorted { $0.value.distance(to: start) < $1.value.distance(to: start) }.prefix(2)
        let ends = letters.sorted { $0.value.distance(to: end) < $1.value.distance(to: end) }.prefix(2)
        let sampled = Self.resample(path)
        var ranked: [RankedWord] = []
        for a in starts { for b in ends {
            for word in endpoints["\(a.key)\(b.key)"] ?? [] {
                let points = word.compactMap { letters[$0] }
                guard points.count == word.count else { continue }
                let template = Self.resample(points)
                // Banded dynamic time warping tolerates uneven finger speed.
                var previous = Array(repeating: Double.infinity, count: 33); previous[0] = 0
                for i in 1...32 {
                    var current = Array(repeating: Double.infinity, count: 33)
                    for j in max(1, i - 6)...min(32, i + 6) {
                        current[j] = sampled[i - 1].distance(to: template[j - 1]) + min(previous[j], previous[j - 1], current[j - 1])
                    }
                    previous = current
                }
                let shape = previous[32] / 32
                let endpoint = start.distance(to: points.first!) + end.distance(to: points.last!)
                if shape < 0.20 { ranked.append(RankedWord(word: word, score: -shape * 35 - endpoint * 8 + log(Double(frequencies[word] ?? 1)) * 0.06)) }
            }
        } }
        return ranked.sorted { $0.score == $1.score ? $0.word < $1.word : $0.score > $1.score }.prefix(3).map(\.word)
    }
}
