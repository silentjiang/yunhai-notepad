import Foundation

public struct TextStats: Equatable, Sendable {
    public var line = 1, column = 1, characters = 0, selected = 0
    public init() {}

    /// text 为换行统一成 LF 的正文
    public init(text: NSString, selection: NSRange) {
        let length = text.length
        var units = [unichar](repeating: 0, count: length)
        text.getCharacters(&units, range: NSRange(location: 0, length: length))
        let caret = min(selection.location, length)
        var lineStart = 0
        for i in 0..<caret where units[i] == 10 { line += 1; lineStart = i + 1 }
        column = caret - lineStart + 1
        characters = length
        selected = selection.length
    }
}

public enum TextTools {
    public static func find(_ query: String, in text: NSString, from selection: NSRange,
                            backwards: Bool, matchCase: Bool, wrap: Bool) -> NSRange? {
        guard !query.isEmpty else { return nil }
        var options: NSString.CompareOptions = [.literal]
        if !matchCase { options.insert(.caseInsensitive) }
        if backwards { options.insert(.backwards) }
        let whole = NSRange(location: 0, length: text.length)
        let end = min(NSMaxRange(selection), text.length)
        let part = backwards
            ? NSRange(location: 0, length: min(selection.location, text.length))
            : NSRange(location: end, length: text.length - end)
        var hit = text.range(of: query, options: options, range: part)
        if hit.location == NSNotFound, wrap { hit = text.range(of: query, options: options, range: whole) }
        return hit.location == NSNotFound ? nil : hit
    }

    public static func matches(_ range: NSRange, in text: NSString, query: String, matchCase: Bool) -> Bool {
        guard range.length > 0, NSMaxRange(range) <= text.length else { return false }
        let options: NSString.CompareOptions = matchCase ? [.literal] : [.literal, .caseInsensitive]
        return NSEqualRanges(text.range(of: query, options: options, range: range), range)
    }

    public static func replaceAll(_ query: String, with replacement: String, in text: NSString,
                                  matchCase: Bool) -> (text: String, count: Int) {
        let out = NSMutableString(string: text as String)
        guard !query.isEmpty else { return (out as String, 0) }
        var options: NSString.CompareOptions = [.literal]
        if !matchCase { options.insert(.caseInsensitive) }
        let count = out.replaceOccurrences(of: query, with: replacement, options: options,
                                           range: NSRange(location: 0, length: out.length))
        return (out as String, count)
    }

    /// 第 number 行（从 1 开始）的起点；超出总行数返回 nil
    public static func lineStart(_ number: Int, in text: NSString) -> Int? {
        guard number >= 1 else { return nil }
        var line = 1, position = 0
        while line < number {
            let hit = text.range(of: "\n", options: .literal,
                                 range: NSRange(location: position, length: text.length - position))
            if hit.location == NSNotFound { return nil }
            position = hit.location + 1
            line += 1
        }
        return position
    }

    /// 时间在前、日期在后，格式随系统
    public static func timeDate(_ date: Date = Date(), locale: Locale = .current) -> String {
        let time = DateFormatter(), day = DateFormatter()
        time.locale = locale; day.locale = locale
        time.timeStyle = .short; time.dateStyle = .none
        day.timeStyle = .none; day.dateStyle = .short
        return time.string(from: date) + " " + day.string(from: date)
    }

    /// 第一行是 .LOG 的文件，打开时在末尾追加时间
    public static func isLog(_ text: String) -> Bool {
        text.utf8.elementsEqual(".LOG".utf8) || text.utf8.starts(with: ".LOG\n".utf8)
    }

    /// 页眉页脚：&f 文件名 &p 页码 &d 日期 &t 时间 && 与号；&l &c &r 左中右，默认居中
    public static func headerFooter(_ pattern: String, file: String, page: Int,
                                    date: Date = Date()) -> (left: String, center: String, right: String) {
        var parts = ["", "", ""], slot = 1
        var chars = Array(pattern)[...]
        while let c = chars.popFirst() {
            guard c == "&", let code = chars.popFirst() else { parts[slot].append(c); continue }
            switch code.lowercased() {
            case "l": slot = 0
            case "c": slot = 1
            case "r": slot = 2
            case "f": parts[slot] += file
            case "p": parts[slot] += String(page)
            case "d": parts[slot] += DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .none)
            case "t": parts[slot] += DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
            case "&": parts[slot] += "&"
            default: parts[slot] += "&" + String(code)
            }
        }
        return (parts[0], parts[1], parts[2])
    }
}
