import Foundation

enum LineEnding: Int, CaseIterable {
    case crlf, lf, cr

    var name: String {
        switch self {
        case .crlf: return "CR+LF"
        case .lf: return "LF"
        case .cr: return "CR"
        }
    }
    var string: String {
        switch self {
        case .crlf: return "\r\n"
        case .lf: return "\n"
        case .cr: return "\r"
        }
    }

    /// 最初に見つかった改行の種類で判定（無ければ LF）
    static func detect(_ s: String) -> LineEnding {
        let ns = s as NSString
        if ns.range(of: "\r\n").location != NSNotFound { return .crlf }
        if ns.range(of: "\r").location != NSNotFound { return .cr }
        return .lf
    }

    /// 内部では常に LF で持つ
    static func normalize(_ s: String) -> String {
        guard (s as NSString).range(of: "\r").location != NSNotFound else { return s }
        return s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}

struct TextEncoding: Equatable {
    let name: String
    let encoding: String.Encoding
    let bom: Bool

    static let all: [TextEncoding] = [
        TextEncoding(name: "UTF-8", encoding: .utf8, bom: false),
        TextEncoding(name: "UTF-8 (BOM付)", encoding: .utf8, bom: true),
        TextEncoding(name: "Shift_JIS", encoding: .shiftJIS, bom: false),
        TextEncoding(name: "EUC-JP", encoding: .japaneseEUC, bom: false),
        TextEncoding(name: "JIS (ISO-2022-JP)", encoding: .iso2022JP, bom: false),
        TextEncoding(name: "UTF-16LE (BOM付)", encoding: .utf16LittleEndian, bom: true),
        TextEncoding(name: "UTF-16BE (BOM付)", encoding: .utf16BigEndian, bom: true),
    ]
    static let utf8 = all[0]

    var bomBytes: [UInt8] {
        guard bom else { return [] }
        switch encoding {
        case .utf8: return [0xEF, 0xBB, 0xBF]
        case .utf16LittleEndian: return [0xFF, 0xFE]
        case .utf16BigEndian: return [0xFE, 0xFF]
        default: return []
        }
    }

    func decode(_ data: Data) -> String? {
        let bytes = bomBytes
        if !bytes.isEmpty, data.starts(with: bytes) {
            return String(data: data.dropFirst(bytes.count), encoding: encoding)
        }
        return String(data: data, encoding: encoding)
    }

    func encode(_ s: String) -> Data? {
        guard let body = s.data(using: encoding, allowLossyConversion: false) else { return nil }
        return Data(bomBytes) + body
    }

    /// 文字コードの自動判定。BOM → UTF-8 → JIS → Shift_JIS / EUC-JP の順に試す
    static func detect(_ data: Data) -> (TextEncoding, String) {
        if data.isEmpty { return (utf8, "") }
        for enc in all where enc.bom && data.starts(with: enc.bomBytes) {
            if let s = enc.decode(data) { return (enc, s) }
        }
        // JIS は 7 ビット（ASCII の範囲）だけでできていて UTF-8 としても読めてしまうため、UTF-8 より先に見る。
        // 漢字への切り替え（ESC $ @ / ESC $ B）か半角カナ・ローマ字への切り替え（ESC ( I / ESC ( J）があれば JIS
        let hasHighBytes = data.contains { $0 >= 0x80 }
        if !hasHighBytes, Self.hasJISEscape(data), let s = String(data: data, encoding: .iso2022JP) {
            return (all[4], s)
        }

        if let s = String(data: data, encoding: .utf8) { return (utf8, s) }

        let sjis = String(data: data, encoding: .shiftJIS)
        let euc = String(data: data, encoding: .japaneseEUC)
        switch (sjis, euc) {
        case let (s?, e?):
            // 0x80–0xA0（0x8E/0x8F 以外）は EUC-JP には出てこない → Shift_JIS
            let sjisOnly = data.contains { $0 >= 0x80 && $0 <= 0xA0 && $0 != 0x8E && $0 != 0x8F }
            return sjisOnly ? (all[2], s) : (all[3], e)
        case let (s?, nil): return (all[2], s)
        case let (nil, e?): return (all[3], e)
        default:
            return (utf8, String(decoding: data, as: UTF8.self))
        }
    }

    private static func hasJISEscape(_ data: Data) -> Bool {
        let b = [UInt8](data)
        guard b.count >= 3 else { return false }
        for i in 0..<(b.count - 2) where b[i] == 0x1B {
            switch (b[i + 1], b[i + 2]) {
            case (0x24, 0x40), (0x24, 0x42), (0x28, 0x49), (0x28, 0x4A): return true
            default: continue
            }
        }
        return false
    }
}
