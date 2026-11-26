import AppKit

extension Notification.Name {
    static let prefsChanged = Notification.Name("MaruhidePrefsChanged")
}

/// アプリ全体の表示設定（UserDefaults に保存）
enum Prefs {
    private static let d = UserDefaults.standard

    private static func bool(_ key: String, _ def: Bool) -> Bool {
        d.object(forKey: key) as? Bool ?? def
    }

    private static func set(_ value: Any, _ key: String) {
        d.set(value, forKey: key)
        NotificationCenter.default.post(name: .prefsChanged, object: nil)
    }

    static var showInvisibles: Bool {
        get { bool("showInvisibles", true) }
        set { set(newValue, "showInvisibles") }
    }
    static var showLineNumbers: Bool {
        get { bool("showLineNumbers", true) }
        set { set(newValue, "showLineNumbers") }
    }
    static var showRuler: Bool {
        get { bool("showRuler", true) }
        set { set(newValue, "showRuler") }
    }
    static var wrap: Bool {
        get { bool("wrap", true) }
        set { set(newValue, "wrap") }
    }
    static var fontSize: CGFloat {
        get { (d.object(forKey: "fontSize") as? Double).map { CGFloat($0) } ?? 14 }
        set { set(Double(min(max(newValue, 8), 48)), "fontSize") }
    }
    static var tabWidth: Int {
        get { d.object(forKey: "tabWidth") as? Int ?? 4 }
        set { set(newValue, "tabWidth") }
    }

    /// 秀丸の雰囲気に近い日本語等幅フォントを優先（全角＝半角2文字分になり、ルーラーと桁が揃う）
    static var font: NSFont {
        for name in ["Osaka-Mono", "UDEVGothic-Regular", "HackGen-Regular", "Menlo-Regular"] {
            if let f = NSFont(name: name, size: fontSize) { return f }
        }
        return NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }
}

/// 配色（ライト固定・秀丸のクラシックな見た目）
enum Theme {
    static let text = NSColor(white: 0.08, alpha: 1)
    static let background = NSColor.white
    static let gutter = NSColor(calibratedRed: 0.95, green: 0.95, blue: 0.93, alpha: 1)
    static let gutterText = NSColor(calibratedRed: 0.45, green: 0.45, blue: 0.45, alpha: 1)
    static let gutterCurrent = NSColor(calibratedRed: 0.75, green: 0.10, blue: 0.10, alpha: 1)
    static let border = NSColor(calibratedWhite: 0.78, alpha: 1)
    static let ruler = NSColor(calibratedRed: 0.91, green: 0.91, blue: 0.89, alpha: 1)
    static let rulerTick = NSColor(calibratedWhite: 0.40, alpha: 1)
    static let rulerCaret = NSColor(calibratedRed: 0.20, green: 0.42, blue: 0.80, alpha: 1)
    static let newlineMark = NSColor(calibratedRed: 0.10, green: 0.62, blue: 0.80, alpha: 1)
    static let tabMark = NSColor(calibratedWhite: 0.70, alpha: 1)
    static let zenkakuMark = NSColor(calibratedWhite: 0.65, alpha: 1)
    static let eofMark = NSColor(calibratedRed: 0.10, green: 0.62, blue: 0.80, alpha: 1)
    static let caretLine = NSColor(calibratedRed: 0.25, green: 0.40, blue: 0.95, alpha: 0.75)
    static let selection = NSColor(calibratedRed: 0.70, green: 0.82, blue: 1.0, alpha: 1)
}
