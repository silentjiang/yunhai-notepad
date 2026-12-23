import XCTest
@testable import NotepadCore

final class CoreTests: XCTestCase {
    private func roundTrip(_ bytes: [UInt8], _ expected: FileEncoding, file: StaticString = #filePath, line: UInt = #line) {
        let doc = TextCodec.decode(Data(bytes))
        XCTAssertEqual(doc.format.encoding, expected, file: file, line: line)
        XCTAssertEqual(try TextCodec.encode(doc.text, format: doc.format, base: doc), Data(bytes), file: file, line: line)
    }

    func testEncodings() {
        let s = "你好，Notepad\r\n第二行 😀\r\n"
        roundTrip(Array(s.utf8), .utf8)
        roundTrip([0xEF, 0xBB, 0xBF] + Array(s.utf8), .utf8BOM)
        let le = s.utf16.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] }
        let be = s.utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 255)] }
        roundTrip([0xFF, 0xFE] + le, .utf16LE)
        roundTrip([0xFE, 0xFF] + be, .utf16BE)
        let ascii = Array("hello\r\nworld".utf8)
        roundTrip(ascii.flatMap { [$0, 0] }, .utf16LENoBOM)
        roundTrip(ascii.flatMap { [0, $0] }, .utf16BENoBOM)
        roundTrip([], .utf8)
        roundTrip([0xEF, 0xBB, 0xBF], .utf8BOM)
    }

    func testANSI() throws {
        // “你好—·记事本” 的 Windows 936 字节
        let gbk: [UInt8] = [0xC4, 0xE3, 0xBA, 0xC3, 0xA1, 0xAA, 0xA1, 0xA4, 0xBC, 0xC7, 0xCA, 0xC2, 0xB1, 0xBE, 13, 10]
        let doc = TextCodec.decode(Data(gbk))
        XCTAssertEqual(Array(doc.text.unicodeScalars), Array("你好\u{2014}\u{B7}记事本\n".unicodeScalars))
        roundTrip(gbk, .ansi(936))
        roundTrip([0x6E, 0x61, 0xEF, 0x76, 0x65], .ansi(1252))          // naïve
        roundTrip([0x63, 0x61, 0x66, 0xE9, 0x20, 0x80], .ansi(1252))    // café €
        XCTAssertThrowsError(try TextCodec.encode("好😀", format: .init(encoding: .ansi(936)))) {
            XCTAssertEqual($0 as? CodecError, .unencodable("😀"))
        }
    }

    func testAnyBytesRoundTrip() {
        var g = SystemRandomNumberGenerator()
        for _ in 0..<3000 {
            let bytes = (0..<Int.random(in: 0...60, using: &g)).map { _ in
                Bool.random() ? [10, 13, 0, 0xEF, 0xBB, 0xBF, 0xFE, 0xFF, 0xD8, 65].randomElement()! : UInt8.random(in: 0...255, using: &g)
            }
            let doc = TextCodec.decode(Data(bytes))
            XCTAssertEqual(try TextCodec.encode(doc.text, format: doc.format, base: doc), Data(bytes), "\(bytes)")
        }
    }

    func testMixedLineEndings() throws {
        let doc = TextCodec.decode(Data("a\r\nb\nc\r\nd\re\r\nf".utf8))
        func save(_ t: String) throws -> String { String(decoding: try TextCodec.encode(t, format: doc.format, base: doc), as: UTF8.self) }
        XCTAssertEqual(doc.format.lineEnding, .crlf)
        XCTAssertEqual(Array(try save("a\nX\nb\nc\nd\nY\ne\nf").utf8), Array("a\r\nX\r\nb\nc\r\nd\rY\r\ne\r\nf".utf8))
        XCTAssertEqual(Array(try save("a\nBB\nc\nd\ne\nf").utf8), Array("a\r\nBB\nc\r\nd\re\r\nf".utf8))
        XCTAssertEqual(Array(try TextCodec.encode(doc.text, format: .init(lineEnding: .lf), base: doc)), Array("a\nb\nc\nd\ne\nf".utf8))
    }

    func testKeepsUnicodeForm() throws {
        // e + 组合重音 不能变成单个 é；行分隔符等也不能动
        let bytes = Array("e\u{301}\u{2028}\u{85}\u{FEFF}x\n".utf8)
        roundTrip(bytes, .utf8)
        XCTAssertEqual(TextCodec.decode(Data(bytes)).format.lineEnding, .lf)
        XCTAssertEqual(TextCodec.decode(Data()).format.lineEnding, .crlf)
    }

    func testTools() {
        let t = "Abc abc\nABC" as NSString
        let zero = NSRange(location: 0, length: 0)
        XCTAssertEqual(TextTools.find("abc", in: t, from: zero, backwards: false, matchCase: true, wrap: true)?.location, 4)
        XCTAssertEqual(TextTools.find("abc", in: t, from: zero, backwards: true, matchCase: false, wrap: true)?.location, 8)
        XCTAssertNil(TextTools.find("abc", in: t, from: zero, backwards: true, matchCase: false, wrap: false))
        XCTAssertEqual(TextTools.replaceAll("abc", with: "x", in: t, matchCase: false).text, "x x\nx")
        let stats = TextStats(text: t, selection: NSRange(location: 9, length: 2))
        XCTAssertEqual([stats.line, stats.column, stats.characters, stats.selected], [2, 2, 11, 2])
        XCTAssertEqual(TextTools.lineStart(2, in: t), 8)
        XCTAssertNil(TextTools.lineStart(3, in: t))
        XCTAssertTrue(TextTools.isLog(".LOG\nx")); XCTAssertFalse(TextTools.isLog(".LOGS"))
        let h = TextTools.headerFooter("&l&f&rPage &p", file: "a.txt", page: 3)
        XCTAssertEqual([h.left, h.center, h.right], ["a.txt", "", "Page 3"])
    }
}
