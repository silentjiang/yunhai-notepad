import Foundation

/// 换行符。编辑器里统一用 LF，保存时再还原。
public enum LineEnding: String, Codable, CaseIterable, Sendable {
    case crlf, lf, cr

    public var units: [UInt16] {
        switch self {
        case .crlf: return [13, 10]
        case .lf: return [10]
        case .cr: return [13]
        }
    }

    /// 状态栏显示的名称
    public var title: String {
        switch self {
        case .crlf: return "Windows (CRLF)"
        case .lf: return "Unix (LF)"
        case .cr: return "Macintosh (CR)"
        }
    }
}

public enum FileEncoding: Codable, Hashable, Sendable {
    case utf8, utf8BOM, utf16LE, utf16BE
    /// 没有 BOM 的 UTF-16。只在打开这种文件时出现，保存时同样不加 BOM。
    case utf16LENoBOM, utf16BENoBOM
    /// Windows 代码页（即通常说的“ANSI”）
    case ansi(Int)

    public static let latin1 = FileEncoding.ansi(28591)

    public var title: String {
        switch self {
        case .utf8: return "UTF-8"
        case .utf8BOM: return "带有 BOM 的 UTF-8"
        case .utf16LE: return "UTF-16 LE"
        case .utf16BE: return "UTF-16 BE"
        case .utf16LENoBOM: return "UTF-16 LE（无 BOM）"
        case .utf16BENoBOM: return "UTF-16 BE（无 BOM）"
        case .ansi(let page): return "ANSI（\(Self.pageNames[page] ?? String(page))）"
        }
    }

    public static let pageNames: [Int: String] = [
        936: "936 简体中文", 1252: "1252 西欧", 950: "950 繁体中文",
        932: "932 日文", 949: "949 韩文", 28591: "Latin-1",
    ]

    /// “另存为 / 编码”菜单里可选的编码
    public static let choices: [FileEncoding] = [
        .ansi(936), .ansi(1252), .utf16LE, .utf16BE, .utf8, .utf8BOM,
    ]

    static func foundationEncoding(page: Int) -> String.Encoding? {
        // 高位 0x80000000 | CFStringEncoding（kCFStringEncodingDOSChineseSimplif 等）
        switch page {
        case 936: return String.Encoding(rawValue: 0x8000_0421)
        case 950: return String.Encoding(rawValue: 0x8000_0423)
        case 932: return String.Encoding(rawValue: 0x8000_0420)
        case 949: return String.Encoding(rawValue: 0x8000_0422)
        case 1252: return .windowsCP1252
        case 28591: return .isoLatin1
        default: return nil
        }
    }
}

public struct TextFormat: Codable, Hashable, Sendable {
    public var encoding: FileEncoding
    public var lineEnding: LineEnding
    public init(encoding: FileEncoding = .utf8, lineEnding: LineEnding = .crlf) {
        self.encoding = encoding
        self.lineEnding = lineEnding
    }
}

public enum CodecError: Error, Equatable {
    /// 当前编码存不下的第一个字符
    case unencodable(String)
    /// 指定的编码解不开这个文件（重新编码后与原字节不一致）
    case cannotDecode
}

/// 打开的文件：原始字节 + 解码结果。
public struct DecodedText: Sendable {
    public let data: Data
    /// 换行统一成 LF 的正文
    public let text: String
    public let format: TextFormat
    /// 只有换行符混用的文件才有值：每个换行原来用的是哪一种
    public let mixedEndings: [LineEnding]?
}

public enum TextCodec {
    // MARK: 打开

    /// 自动识别编码。结果保证：不改动直接保存，字节与原文件完全一致。
    /// - Parameter ansiPage: 用户指定的 ANSI 代码页；nil 为自动判断
    public static func decode(_ data: Data, ansiPage: Int? = nil) -> DecodedText {
        let bytes = [UInt8](data)
        var candidates: [FileEncoding] = []
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { candidates.append(.utf8BOM) }
        if bytes.starts(with: [0xFF, 0xFE]) { candidates.append(.utf16LE) }
        if bytes.starts(with: [0xFE, 0xFF]) { candidates.append(.utf16BE) }
        if let guess = guessUTF16(bytes) { candidates.append(guess) }
        candidates.append(.utf8)
        if let ansiPage { candidates.append(.ansi(ansiPage)) }
        candidates += looksLikeGBK(bytes) ? [.ansi(936), .ansi(1252)] : [.ansi(1252), .ansi(936)]
        for encoding in candidates {
            if let result = try? decode(data, as: encoding) { return result }
        }
        // Latin-1 与 256 个字节值一一对应，必定成功
        return try! decode(data, as: .latin1)
    }

    /// 用指定编码打开；不能无损还原时抛错，而不是悄悄替换字符。
    public static func decode(_ data: Data, as encoding: FileEncoding) throws -> DecodedText {
        guard let raw = rawString(data, encoding),
              let back = try? bytes(of: Array(raw.utf16), encoding), back == data
        else { throw CodecError.cannotDecode }

        let (units, endings) = normalize(Array(raw.utf16))
        var counts: [LineEnding: Int] = [:]
        for ending in endings { counts[ending, default: 0] += 1 }
        var main = endings.first ?? .crlf
        for ending in LineEnding.allCases where counts[ending, default: 0] > counts[main, default: 0] { main = ending }
        return DecodedText(
            data: data,
            text: String(decoding: units, as: UTF16.self),
            format: TextFormat(encoding: encoding, lineEnding: main),
            mixedEndings: counts.count > 1 ? endings : nil)
    }

    private static func rawString(_ data: Data, _ encoding: FileEncoding) -> String? {
        let bytes = [UInt8](data)
        func utf16(_ body: ArraySlice<UInt8>, little: Bool) -> String? {
            guard body.count % 2 == 0 else { return nil }
            var units: [UInt16] = []
            units.reserveCapacity(body.count / 2)
            var i = body.startIndex
            while i < body.endIndex {
                let a = UInt16(body[i]), b = UInt16(body[i + 1])
                units.append(little ? b << 8 | a : a << 8 | b)
                i += 2
            }
            return String(decoding: units, as: UTF16.self)
        }
        switch encoding {
        case .utf8: return String(decoding: bytes, as: UTF8.self)
        case .utf8BOM:
            guard bytes.starts(with: [0xEF, 0xBB, 0xBF]) else { return nil }
            return String(decoding: bytes.dropFirst(3), as: UTF8.self)
        case .utf16LE:
            guard bytes.starts(with: [0xFF, 0xFE]) else { return nil }
            return utf16(bytes.dropFirst(2), little: true)
        case .utf16BE:
            guard bytes.starts(with: [0xFE, 0xFF]) else { return nil }
            return utf16(bytes.dropFirst(2), little: false)
        case .utf16LENoBOM: return utf16(bytes[...], little: true)
        case .utf16BENoBOM: return utf16(bytes[...], little: false)
        case .ansi(let page):
            guard let encoding = FileEncoding.foundationEncoding(page: page) else { return nil }
            if data.isEmpty { return "" }
            return String(data: data, encoding: encoding)
        }
    }

    // MARK: 保存

    /// - Parameter base: 打开时的内容，用来还原混用的换行符；新文件传 nil
    public static func encode(_ text: String, format: TextFormat, base: DecodedText? = nil) throws -> Data {
        // 粘贴进来的内容可能带 CR，先统一
        let (units, _) = normalize(Array(text.utf16))
        let lines = units.split(separator: 10, omittingEmptySubsequences: false)
        var endings = [LineEnding](repeating: format.lineEnding, count: lines.count - 1)
        if let base, let original = base.mixedEndings, base.format.lineEnding == format.lineEnding {
            restore(&endings, lines: lines, original: original, baseText: base.text)
        }
        var out: [UInt16] = []
        out.reserveCapacity(units.count + endings.count)
        for (i, line) in lines.enumerated() {
            out.append(contentsOf: line)
            if i < endings.count { out.append(contentsOf: endings[i].units) }
        }
        return try bytes(of: out, format.encoding)
    }

    /// 没改过的行沿用原来的换行符，新增或改过的行用文件的主要换行符。
    private static func restore(_ endings: inout [LineEnding], lines: [ArraySlice<UInt16>],
                                original: [LineEnding], baseText: String) {
        let old = Array(baseText.utf16).split(separator: 10, omittingEmptySubsequences: false)
        let limit = min(old.count, lines.count)
        var head = 0
        while head < limit, old[head] == lines[head] { head += 1 }
        var tail = 0
        while tail < limit - head, old[old.count - 1 - tail] == lines[lines.count - 1 - tail] { tail += 1 }

        func copy(_ from: Int, _ to: Int) {
            if from < original.count, to < endings.count { endings[to] = original[from] }
        }
        for i in 0..<head { copy(i, i) }
        for i in 0..<tail { copy(old.count - 1 - i, lines.count - 1 - i) }

        let a = Array(old[head..<(old.count - tail)]), b = Array(lines[head..<(lines.count - tail)])
        if a.count == b.count {   // 只在行内修改：逐行对应
            for i in a.indices { copy(head + i, head + i) }
        } else if a.count <= 3000, b.count <= 3000 {
            var removed = Set<Int>(), inserted = Set<Int>()
            for change in b.difference(from: a) {
                switch change {
                case .remove(let offset, _, _): removed.insert(offset)
                case .insert(let offset, _, _): inserted.insert(offset)
                }
            }
            let kept = zip(a.indices.filter { !removed.contains($0) }, b.indices.filter { !inserted.contains($0) })
            for (i, j) in kept { copy(head + i, head + j) }
        }
    }

    private static func bytes(of units: [UInt16], _ encoding: FileEncoding) throws -> Data {
        func utf16(bom: Bool, little: Bool) -> Data {
            var out: [UInt8] = []
            out.reserveCapacity(units.count * 2 + 2)
            for unit in (bom ? [0xFEFF] : []) + units {
                let low = UInt8(unit & 0xFF), high = UInt8(unit >> 8)
                out.append(little ? low : high)
                out.append(little ? high : low)
            }
            return Data(out)
        }
        switch encoding {
        case .utf8: return Data(String(decoding: units, as: UTF16.self).utf8)
        case .utf8BOM: return Data([0xEF, 0xBB, 0xBF]) + Data(String(decoding: units, as: UTF16.self).utf8)
        case .utf16LE: return utf16(bom: true, little: true)
        case .utf16BE: return utf16(bom: true, little: false)
        case .utf16LENoBOM: return utf16(bom: false, little: true)
        case .utf16BENoBOM: return utf16(bom: false, little: false)
        case .ansi(let page):
            guard let target = FileEncoding.foundationEncoding(page: page) else { throw CodecError.cannotDecode }
            let string = String(decoding: units, as: UTF16.self)
            if string.isEmpty { return Data() }
            if let data = string.data(using: target, allowLossyConversion: false) { return data }
            let bad = string.unicodeScalars.first {
                String($0).data(using: target, allowLossyConversion: false) == nil
            }
            throw CodecError.unencodable(bad.map { String($0) } ?? "?")
        }
    }

    // MARK: 辅助

    /// CRLF / CR / LF 全部变成 LF，并记下原来的种类
    static func normalize(_ units: [UInt16]) -> ([UInt16], [LineEnding]) {
        var out: [UInt16] = [], endings: [LineEnding] = []
        out.reserveCapacity(units.count)
        var i = 0
        while i < units.count {
            switch units[i] {
            case 13 where i + 1 < units.count && units[i + 1] == 10:
                out.append(10); endings.append(.crlf); i += 1
            case 13: out.append(10); endings.append(.cr)
            case 10: out.append(10); endings.append(.lf)
            default: out.append(units[i])
            }
            i += 1
        }
        return (out, endings)
    }

    /// 无 BOM 的 UTF-16：英文和换行会在奇数或偶数位置留下大量 0
    private static func guessUTF16(_ bytes: [UInt8]) -> FileEncoding? {
        guard bytes.count >= 4, bytes.count % 2 == 0 else { return nil }
        var zeros = [0, 0]
        let sample = bytes.prefix(8192)
        for (i, byte) in sample.enumerated() where byte == 0 { zeros[i % 2] += 1 }
        let half = sample.count / 2
        if zeros[1] * 10 > half * 3, zeros[0] * 20 < half { return .utf16LENoBOM }
        if zeros[0] * 10 > half * 3, zeros[1] * 20 < half { return .utf16BENoBOM }
        return nil
    }

    /// 双字节对大多落在 GB2312 区才当作中文，避免把 naïve 这类西文误判成汉字
    private static func looksLikeGBK(_ bytes: [UInt8]) -> Bool {
        var pairs = 0, common = 0, i = 0
        while i < bytes.count {
            guard bytes[i] >= 0x80 else { i += 1; continue }
            guard i + 1 < bytes.count else { break }
            pairs += 1
            let lead = bytes[i], trail = bytes[i + 1]
            if (0xA1...0xF7).contains(lead), trail >= 0xA1 { common += 1 }
            i += 2
        }
        return pairs > 0 && common * 10 >= pairs * 7
    }
}
