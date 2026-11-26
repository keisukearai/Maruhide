import AppKit

/// 検索・置換ダイアログ（正規表現対応）
final class FindPanel: NSObject, NSWindowDelegate {
    static let shared = FindPanel()

    private var panel: NSPanel!
    private let findField = NSTextField()
    private let replaceField = NSTextField()
    private let regexCheck = NSButton(checkboxWithTitle: "正規表現", target: nil, action: nil)
    private let caseCheck = NSButton(checkboxWithTitle: "大文字と小文字を区別", target: nil, action: nil)
    private let messageLabel = NSTextField(labelWithString: "")

    private var editor: EditorWindowController? {
        NSApp.mainWindow?.windowController as? EditorWindowController
    }

    private override init() {
        super.init()
        build()
    }

    private func build() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 520, height: 168),
                        styleMask: [.titled, .closable, .utilityWindow],
                        backing: .buffered, defer: false)
        panel.title = "検索・置換"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.appearance = NSAppearance(named: .aqua)
        panel.delegate = self

        let findLabel = NSTextField(labelWithString: "検索:")
        let replaceLabel = NSTextField(labelWithString: "置換:")
        for f in [findField, replaceField] {
            f.font = NSFont(name: "Osaka-Mono", size: 13) ?? .monospacedSystemFont(ofSize: 13, weight: .regular)
            f.usesSingleLineMode = true
            f.cell?.isScrollable = true
        }
        findField.target = self
        findField.action = #selector(findNext(_:))
        regexCheck.state = UserDefaults.standard.bool(forKey: "findRegex") ? .on : .off
        caseCheck.state = UserDefaults.standard.bool(forKey: "findCase") ? .on : .off
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.font = .systemFont(ofSize: 11)

        let upButton = NSButton(title: "上検索", target: self, action: #selector(findPrevious(_:)))
        let downButton = NSButton(title: "下検索", target: self, action: #selector(findNext(_:)))
        downButton.keyEquivalent = "\r"
        let replaceButton = NSButton(title: "置換", target: self, action: #selector(replace(_:)))
        let replaceAllButton = NSButton(title: "すべて置換", target: self, action: #selector(replaceAll(_:)))

        let grid = NSGridView(views: [
            [findLabel, findField],
            [replaceLabel, replaceField],
            [NSGridCell.emptyContentView, NSStackView(views: [regexCheck, caseCheck])],
            [NSGridCell.emptyContentView, NSStackView(views: [upButton, downButton, replaceButton, replaceAllButton, messageLabel])],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        grid.translatesAutoresizingMaskIntoConstraints = false

        let content = panel.contentView!
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            grid.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -16),
            findField.widthAnchor.constraint(greaterThanOrEqualToConstant: 400),
        ])
    }

    // MARK: - 表示

    func show(focusReplace: Bool = false) {
        if let tv = editor?.textView {
            let sel = tv.selectedRange()
            if sel.length > 0, sel.length < 500, let s = tv.string.substring(nsRange: sel), !s.contains("\n") {
                findField.stringValue = regexCheck.state == .on ? NSRegularExpression.escapedPattern(for: s) : s
            }
        }
        if !panel.isVisible { panel.center() }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(focusReplace ? replaceField : findField)
        messageLabel.stringValue = ""
    }

    func useSelectionForFind() {
        guard let tv = editor?.textView, let s = tv.string.substring(nsRange: tv.selectedRange()), !s.isEmpty
        else { NSSound.beep(); return }
        findField.stringValue = regexCheck.state == .on ? NSRegularExpression.escapedPattern(for: s) : s
    }

    // MARK: - 検索

    private func makeRegex() -> NSRegularExpression? {
        UserDefaults.standard.set(regexCheck.state == .on, forKey: "findRegex")
        UserDefaults.standard.set(caseCheck.state == .on, forKey: "findCase")
        let text = findField.stringValue
        guard !text.isEmpty else { NSSound.beep(); return nil }
        let pattern = regexCheck.state == .on ? text : NSRegularExpression.escapedPattern(for: text)
        var opts: NSRegularExpression.Options = [.anchorsMatchLines]
        if caseCheck.state == .off { opts.insert(.caseInsensitive) }
        do {
            return try NSRegularExpression(pattern: pattern, options: opts)
        } catch {
            message("正規表現が正しくありません")
            NSSound.beep()
            return nil
        }
    }

    private var template: String {
        regexCheck.state == .on ? Self.regexTemplate(replaceField.stringValue)
            : NSRegularExpression.escapedTemplate(for: replaceField.stringValue)
    }

    /// 置換文字列の \n・\t を改行・タブにする（秀丸と同じ書き方）。
    /// NSRegularExpression のテンプレートは「\x」を「x」そのものとして扱うので、ここで先に変換する。
    /// \\ や \$ などはテンプレートの書き方のまま残す
    static func regexTemplate(_ s: String) -> String {
        var out = ""
        var it = s.makeIterator()
        while let c = it.next() {
            guard c == "\\" else { out.append(c); continue }
            guard let n = it.next() else { out.append("\\\\"); break }
            switch n {
            case "n": out.append("\n")
            case "t": out.append("\t")
            default: out.append("\\"); out.append(n)
            }
        }
        return out
    }

    private func message(_ s: String) {
        messageLabel.stringValue = s
    }

    @discardableResult
    private func find(forward: Bool) -> Bool {
        guard let editor, let regex = makeRegex() else { return false }
        let tv = editor.textView
        let ns = tv.string as NSString
        let sel = tv.selectedRange()
        message("")

        var found: NSRange?
        if forward {
            let start = NSMaxRange(sel)
            found = regex.firstMatch(in: tv.string, range: NSRange(location: start, length: ns.length - start))?.range
            if found == nil {
                found = regex.firstMatch(in: tv.string, range: NSRange(location: 0, length: ns.length))?.range
                if found != nil { message("先頭から検索しました") }
            }
        } else {
            found = regex.matches(in: tv.string, range: NSRange(location: 0, length: sel.location)).last?.range
            if found == nil {
                found = regex.matches(in: tv.string, range: NSRange(location: 0, length: ns.length)).last?.range
                if found != nil { message("末尾から検索しました") }
            }
        }
        // 空マッチで同じ位置に留まり続けないようにする
        if let r = found, r.length == 0, r.location == sel.location, sel.length == 0, forward {
            let next = min(r.location + 1, ns.length)
            found = regex.firstMatch(in: tv.string, range: NSRange(location: next, length: ns.length - next))?.range
        }
        guard let r = found else {
            message("見つかりません")
            NSSound.beep()
            return false
        }
        editor.select(r)
        return true
    }

    @objc func findNext(_ sender: Any?) { find(forward: true) }
    @objc func findPrevious(_ sender: Any?) { find(forward: false) }

    @objc func replace(_ sender: Any?) {
        guard let editor, let regex = makeRegex() else { return }
        let tv = editor.textView
        let sel = tv.selectedRange()
        // 選択範囲の外も見えるようにして照合し直す（先読み・後読み・\b・^・$ が検索時と同じ結果になる）
        let opts: NSRegularExpression.MatchingOptions = [.anchored, .withTransparentBounds, .withoutAnchoringBounds]
        if let m = regex.firstMatch(in: tv.string, options: opts, range: sel), m.range == sel {
            let rep = regex.replacementString(for: m, in: tv.string, offset: 0, template: template)
            if tv.shouldChangeText(in: sel, replacementString: rep) {
                tv.textStorage?.replaceCharacters(in: sel, with: rep)
                tv.didChangeText()
                tv.setSelectedRange(NSRange(location: sel.location + (rep as NSString).length, length: 0))
            }
        }
        find(forward: true)
    }

    @objc func replaceAll(_ sender: Any?) {
        guard let editor, let regex = makeRegex() else { return }
        let tv = editor.textView
        let all = NSRange(location: 0, length: (tv.string as NSString).length)
        let count = regex.numberOfMatches(in: tv.string, range: all)
        guard count > 0 else { message("見つかりません"); NSSound.beep(); return }
        let result = regex.stringByReplacingMatches(in: tv.string, range: all, withTemplate: template)
        // 1 回の取り消しで戻せるようにまとめて置き換える
        if tv.shouldChangeText(in: all, replacementString: result) {
            tv.textStorage?.replaceCharacters(in: all, with: result)
            tv.didChangeText()
        }
        message("\(count) 個置換しました")
    }
}

extension String {
    func substring(nsRange: NSRange) -> String? {
        guard let r = Range(nsRange, in: self) else { return nil }
        return String(self[r])
    }
}
