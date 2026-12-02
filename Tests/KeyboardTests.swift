import XCTest

final class KeyboardTests: XCTestCase {
    private func model() throws -> LanguageEngine {
        NSLog("Model: resolve resource URLs")
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "en", withExtension: "txt"))
        let bundle = Bundle(for: Self.self)
        NSLog("Model: read mapped index")
        let index = try Data(contentsOf: XCTUnwrap(bundle.url(forResource: "deletes", withExtension: "bin")), options: .mappedIfSafe)
        NSLog("Model: read UTF-8 bigrams")
        let pairs = try String(contentsOf: XCTUnwrap(bundle.url(forResource: "bigrams", withExtension: "txt")), encoding: .utf8)
        NSLog("Model: read UTF-8 lexicon")
        let text = try String(contentsOf: url, encoding: .utf8)
        return LanguageEngine(text: text, deleteData: index, bigrams: pairs, diagnostic: { NSLog("Model stage: %@", $0) })
    }
    func testReferencePositionsAndNoDeadZones() {
        let alphabet = ReferenceLayout.keys(.alphabet)
        XCTAssertEqual(alphabet.filter { $0.y == 0 }.map(\.value), Array("1234567890").map(String.init))
        XCTAssertEqual(alphabet.filter { $0.y == 99.5/560 }.map(\.value), Array("qwertyuiop").map(String.init))
        XCTAssertEqual(alphabet.first { $0.value == "a" }!.x, 0.05, accuracy: 0.0001)
        XCTAssertEqual(alphabet.first { $0.value == "space" }!.width, 0.40, accuracy: 0.0001)
        XCTAssertEqual(ReferenceLayout.keys(.symbols).filter { $0.y == 99.5/5605 }.map(\.value), ["@", "#", "₹", "_", "&", "-", "+", "(", ")", "/"])
        let numeric = ReferenceLayout.keys(.numeric)
        XCTAssertEqual(numeric.first { $0.value == "7" }!.y, 0.55)
        XCTAssertEqual(numeric.first { $0.value == "0" }!.x, 0.38, accuracy: 0.0001)
        for page in KeyboardPage.allCases {
            let keys = ReferenceLayout.keys(page)
            for y in stride(from: 0.005, to: 1.0, by: 0.01) {
                for x in stride(from: 0.005, to: 1.0, by: 0.01) {
                    let hits = keys.filter { x >= $0.x && x < $0.x + $0.width && y >= $0.y && y < $0.y + $0.height }
                    // Alphabet home row intentionally has half-key outer insets.
                    if page == .alphabet && y >= 209.5/560 && y < 322.25/560 && (x < 0.05 || x >= 0.95) { continue }
                    XCTAssertEqual(hits.count, 1, "\(page) \(x),\(y)")
                }
            }
        }
    }
    func testTwoThumbOrderAndCancelledTouches() {
        var input = OrderedInput<String>()
        let a = input.begin(), b = input.begin(), c = input.begin()
        XCTAssertEqual(input.finish(b, value: "b"), [])
        XCTAssertEqual(input.finish(a, value: "a"), ["a", "b"])
        XCTAssertEqual(input.cancel(c), [])
        let d = input.begin()
        XCTAssertEqual(input.finish(d, value: "d"), ["d"])
    }
    func testTenThousandOverlappingTaps() {
        var input = OrderedInput<Int>()
        var output: [Int] = []
        for i in stride(from: 0, to: 10000, by: 2) {
            let a = input.begin(), b = input.begin()
            output += input.finish(b, value: i + 1); output += input.finish(a, value: i)
        }
        XCTAssertEqual(output, Array(0..<10000))
    }
    func testOfflineCorrectionsAndCase() throws {
        let m = try model()
        for (bad, good) in [("teh", "the"), ("adn", "and"), ("recieve", "receive"), ("dont", "don't"), ("Tommorow", "Tomorrow")] {
            XCTAssertEqual(m.correction(for: bad), good)
        }
        XCTAssertNil(m.correction(for: "UPI"))
        XCTAssertNil(m.correction(for: "Rahman"))
        XCTAssertNil(m.correction(for: "colour"))
        XCTAssertNil(m.correction(for: "1234"))
        XCTAssertEqual(LanguageEngine.currentWord("hello, I'm"), "I'm")
        XCTAssertEqual(LanguageEngine.currentWord("hello 👨‍👩‍👧‍👦"), "")
        XCTAssertGreaterThan(m.frequencies.count, 40000)
    }
    func testTwoEditLookupAndDamerauDistance() throws {
        XCTAssertEqual(DeleteIndex.distance("recieve", "receive"), 1)
        XCTAssertEqual(DeleteIndex.distance("keyboarrd", "keyboard"), 1)
        XCTAssertEqual(DeleteIndex.distance("keyboarrf", "keyboard"), 2)
        XCTAssertGreaterThan(DeleteIndex.distance("cat", "elephant"), 2)
        let m = try model()
        XCTAssertTrue(m.suggestions(for: "keyboarrf").contains("keyboard"))
        XCTAssertNil(DeleteIndex(data: Data(repeating: 0, count: 100), lexicon: "test"))
    }
    func testPredictions() throws {
        let m = try model()
        XCTAssertTrue(m.suggestions(for: "", previous: "thank").contains("you"))
        XCTAssertTrue(m.suggestions(for: "morni").contains("morning"))
        XCTAssertTrue(m.suggestions(for: "chai").contains("chai"))
    }
    func testIdealSwipeRecognition() throws {
        let m = try model()
        var topOne = 0
        for word in ["hello", "world", "keyboard", "india", "morning", "please", "thanks", "tomorrow", "chai", "message"] {
            let path = LanguageEngine.resample(word.compactMap { ReferenceLayout.letterCenters[$0] }, count: 64)
            let results = m.swipe(path)
            XCTAssertTrue(results.contains(word), "\(word): \(results)")
            if results.first == word { topOne += 1 }
        }
        XCTAssertGreaterThanOrEqual(topOne, 8)
    }
    func testCorrectionLatency() throws {
        let m = try model()
        measure { for word in ["keyboarf", "typimg", "messsge", "goood", "helo", "recieve", "tommorow", "adn"] { _ = m.correction(for: word) } }
    }
}
