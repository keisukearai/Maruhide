import AppKit

final class EditorWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate, NSTextStorageDelegate {
    let textView: EditorTextView
    let scrollView = NSScrollView()
    let lineIndex = LineIndex()
    private(set) var charWidth: CGFloat = 8
    /// 全体の文字数（改行は数えない）。絵文字・結合文字も見た目の 1 文字で数える
    private var totalChars = 0
    private var countWork: DispatchWorkItem?

    /// 本文。textView.string は読むたびに全文をコピーするので、位置計算や描画ではこちらを使う
    var buffer: NSString { textView.textStorage?.mutableString ?? "" }
    private var lineRuler: LineNumberRuler!
    private var columnRuler: ColumnRuler!

    private let positionLabel = NSTextField(labelWithString: "")
    private let encodingPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let lineEndingPopup = NSPopUpButton(frame: .zero, pullsDown: false)

    var doc: Document? { document as? Document }

    init(document: Document) {
        // TextKit 1 で組み立てる（記号描画のため独自 NSLayoutManager を使う）
        let storage = NSTextStorage()
        let lm = InvisibleLayoutManager()
        storage.addLayoutManager(lm)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        lm.addTextContainer(container)
        textView = EditorTextView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), textContainer: container)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 680),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "MaruhideEditor"
        window.minSize = NSSize(width: 360, height: 240)
        super.init(window: window)
        window.delegate = self
        shouldCascadeWindows = true

        buildLayout()
        configureTextView()
        applyPrefs()
        load(text: document.text)

        NotificationCenter.default.addObserver(self, selector: #selector(prefsChanged),
                                               name: .prefsChanged, object: nil)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled),
                                               name: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func windowDidLoad() {
        super.windowDidLoad()
        window?.center()
    }

    // MARK: - 組み立て

    private func buildLayout() {
        guard let content = window?.contentView else { return }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = false
        scrollView.drawsBackground = true
        scrollView.backgroundColor = Theme.background
        scrollView.documentView = textView

        lineRuler = LineNumberRuler(scrollView: scrollView, editor: self)
        columnRuler = ColumnRuler(scrollView: scrollView, editor: self)
        scrollView.verticalRulerView = lineRuler
        scrollView.horizontalRulerView = columnRuler

        let status = NSView()
        status.translatesAutoresizingMaskIntoConstraints = false
        status.wantsLayer = true
        status.layer?.backgroundColor = Theme.gutter.cgColor
        let topBorder = NSBox()
        topBorder.boxType = .separator
        topBorder.translatesAutoresizingMaskIntoConstraints = false

        positionLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        positionLabel.textColor = NSColor(white: 0.2, alpha: 1)

        for (popup, items, action) in [
            (encodingPopup, TextEncoding.all.map(\.name), #selector(statusEncodingChanged(_:))),
            (lineEndingPopup, LineEnding.allCases.map(\.name), #selector(statusLineEndingChanged(_:))),
        ] {
            popup.addItems(withTitles: items)
            popup.controlSize = .small
            popup.font = NSFont.systemFont(ofSize: 11)
            popup.isBordered = false
            popup.target = self
            popup.action = action
            popup.toolTip = popup === encodingPopup ? "保存するときの文字コード" : "保存するときの改行コード"
        }

        let stack = NSStackView(views: [positionLabel, NSView(), encodingPopup, lineEndingPopup])
        stack.orientation = .horizontal
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 6)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setHuggingPriority(.defaultLow, for: .horizontal)

        status.addSubview(topBorder)
        status.addSubview(stack)
        content.addSubview(scrollView)
        content.addSubview(status)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: content.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: status.topAnchor),
            status.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            status.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            status.heightAnchor.constraint(equalToConstant: 24),
            topBorder.topAnchor.constraint(equalTo: status.topAnchor),
            topBorder.leadingAnchor.constraint(equalTo: status.leadingAnchor),
            topBorder.trailingAnchor.constraint(equalTo: status.trailingAnchor),
            stack.topAnchor.constraint(equalTo: status.topAnchor, constant: 1),
            stack.bottomAnchor.constraint(equalTo: status.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: status.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: status.trailingAnchor),
        ])
    }

    private func configureTextView() {
        let tv = textView
        tv.editor = self
        tv.delegate = self
        tv.textStorage?.delegate = self
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.usesRuler = false
        tv.usesFindBar = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isGrammarCheckingEnabled = false
        tv.smartInsertDeleteEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.backgroundColor = Theme.background
        tv.drawsBackground = true
        tv.insertionPointColor = .black
        tv.textColor = Theme.text
        tv.selectedTextAttributes = [.backgroundColor: Theme.selection]
        tv.textContainerInset = NSSize(width: 2, height: 2)
        tv.isVerticallyResizable = true
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    }

    // MARK: - 設定の反映

    @objc private func prefsChanged() { applyPrefs() }

    private func applyPrefs() {
        let font = Prefs.font
        charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width

        let para = NSMutableParagraphStyle()
        para.tabStops = []
        para.defaultTabInterval = charWidth * CGFloat(Prefs.tabWidth)
        para.lineBreakMode = .byCharWrapping

        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.text, .paragraphStyle: para]
        textView.font = font
        textView.defaultParagraphStyle = para
        textView.typingAttributes = attrs
        if let storage = textView.textStorage, storage.length > 0 {
            storage.beginEditing()
            storage.setAttributes(attrs, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }

        applyWrap()
        scrollView.hasVerticalRuler = true
        scrollView.hasHorizontalRuler = true
        lineRuler.updateThickness()
        // ルーラーは片方だけ消せないため、非表示時は太さ 0 にする
        scrollView.rulersVisible = Prefs.showLineNumbers || Prefs.showRuler
        columnRuler.ruleThickness = Prefs.showRuler ? 18 : 0
        scrollView.tile()
        refreshAll()
    }

    private func applyWrap() {
        let tv = textView
        guard let tc = tv.textContainer else { return }
        if Prefs.wrap {
            scrollView.hasHorizontalScroller = false
            tv.isHorizontallyResizable = false
            tv.autoresizingMask = [.width]
            tc.widthTracksTextView = true
            tv.frame.size.width = scrollView.contentSize.width
            tc.containerSize = NSSize(width: scrollView.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        } else {
            scrollView.hasHorizontalScroller = true
            tc.widthTracksTextView = false
            tc.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            tv.isHorizontallyResizable = true
            tv.autoresizingMask = []
        }
    }

    // MARK: - テキスト

    func load(text: String) {
        textView.string = text
        applyPrefs()
        lineIndex.rebuild(buffer)
        countWork?.cancel()
        countChars()
        lineRuler.updateThickness()
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        updateStatus()
    }

    /// 本文が変わるたびに、変わった範囲だけ行の位置を直す
    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        lineIndex.applyEdit(textStorage.mutableString, editedRange: editedRange, delta: delta)
    }

    func textDidChange(_ notification: Notification) {
        scheduleCount()
        lineRuler.updateThickness()
        refreshAll()
    }

    /// 文字数は書記素（見た目の 1 文字）単位で数えるため全文を見る必要がある。
    /// 大きい文書では打鍵ごとに数えず、入力が 0.3 秒止まってから数える
    private func scheduleCount() {
        countWork?.cancel()
        guard buffer.length > 200_000 else { countChars(); return }
        let work = DispatchWorkItem { [weak self] in
            self?.countChars()
            self?.updateStatus()
        }
        countWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    /// 改行は内部で LF 1 文字に揃えてあるので、行数 - 1 を引けば改行を除いた文字数になる
    private func countChars() {
        totalChars = textView.string.count - (lineIndex.count - 1)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        refreshAll()
    }

    /// 貼り付けなどで入ってきた CR / CRLF は LF に揃える
    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
        guard let s = replacementString, (s as NSString).range(of: "\r").location != NSNotFound else { return true }
        textView.insertText(LineEnding.normalize(s), replacementRange: range)
        return false
    }

    @objc private func scrolled() {
        lineRuler.needsDisplay = true
        columnRuler.needsDisplay = true
    }

    private func refreshAll() {
        textView.needsDisplay = true
        lineRuler?.needsDisplay = true
        columnRuler?.needsDisplay = true
        updateStatus()
    }

    // MARK: - 位置計算

    func lineFragmentRect(forCharacterAt i: Int) -> NSRect {
        guard let lm = textView.layoutManager, let storage = textView.textStorage else { return .zero }
        let len = storage.length
        let lastIsNewline = len > 0 && storage.mutableString.character(at: len - 1) == 10
        if i >= len && (len == 0 || lastIsNewline) {
            lm.ensureLayout(forCharacterRange: NSRange(location: max(len - 1, 0), length: len == 0 ? 0 : 1))
            if lm.extraLineFragmentTextContainer != nil { return lm.extraLineFragmentRect }
            let h = lm.defaultLineHeight(for: Prefs.font)
            return NSRect(x: 0, y: 0, width: 0, height: h)
        }
        let g = lm.glyphIndexForCharacter(at: min(i, len - 1))
        return lm.lineFragmentRect(forGlyphAt: g, effectiveRange: nil)
    }

    /// テキストコンテナ座標でのカーソルの x
    func caretX() -> CGFloat {
        guard let lm = textView.layoutManager, let tc = textView.textContainer, let storage = textView.textStorage
        else { return 0 }
        let i = textView.selectedRange().location
        let len = storage.length
        if i < len {
            let g = lm.glyphIndexForCharacter(at: i)
            return lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: tc).minX
        }
        if len == 0 || storage.mutableString.character(at: len - 1) == 10 {
            return tc.lineFragmentPadding
        }
        let g = lm.glyphIndexForCharacter(at: len - 1)
        return lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: tc).maxX
    }

    /// [EOF] を描く位置（テキストビュー座標、y は行の中央）
    func endOfTextPoint() -> NSPoint {
        guard let storage = textView.textStorage else { return .zero }
        let len = storage.length
        let lineRect = lineFragmentRect(forCharacterAt: len)
        var x = lineRect.minX + (textView.textContainer?.lineFragmentPadding ?? 0)
        if len > 0, storage.mutableString.character(at: len - 1) != 10,
           let lm = textView.layoutManager, let tc = textView.textContainer {
            let g = lm.glyphIndexForCharacter(at: len - 1)
            x = lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: tc).maxX + charWidth * 0.3
        }
        return NSPoint(x: x + textView.textContainerOrigin.x,
                       y: lineRect.midY + textView.textContainerOrigin.y)
    }

    /// 表示桁（全角=2、タブ展開）。1 始まり
    private func displayColumn(lineStart: Int, caret: Int) -> Int {
        let s = buffer.substring(with: NSRange(location: lineStart, length: caret - lineStart))
        let tab = Prefs.tabWidth
        var col = 0
        for u in s.unicodeScalars {
            if u == "\t" { col = (col / tab + 1) * tab } else { col += Self.isWide(u) ? 2 : 1 }
        }
        return col + 1
    }

    private static func isWide(_ u: Unicode.Scalar) -> Bool {
        switch u.value {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3040...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE4F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x1F300...0x1FAFF, 0x20000...0x3FFFD:
            return true
        default:
            return false
        }
    }

    private func updateStatus() {
        let sel = textView.selectedRange()
        let line = lineIndex.line(at: sel.location)
        let col = displayColumn(lineStart: lineIndex.starts[line], caret: sel.location)
        var text = "\(line + 1) 行、\(col) 列　　全 \(totalChars) 文字"
        if sel.length > 0 {
            let s = buffer.substring(with: sel)
            text += "　（\(s.count - s.filter { $0 == "\n" }.count) 文字選択）"
        }
        positionLabel.stringValue = text
        if let doc {
            encodingPopup.selectItem(at: TextEncoding.all.firstIndex(of: doc.textEncoding) ?? 0)
            lineEndingPopup.selectItem(at: doc.lineEnding.rawValue)
        }
    }

    // MARK: - 移動・選択（検索から使う）

    func select(_ range: NSRange) {
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        if range.length > 0 { textView.showFindIndicator(for: range) }
    }

    func goToLine(_ n: Int) {
        let line = min(max(n, 1), lineIndex.count) - 1
        select(NSRange(location: lineIndex.starts[line], length: 0))
    }

    // MARK: - アクション

    override func newWindowForTab(_ sender: Any?) {
        NSDocumentController.shared.newDocument(sender)
    }

    @objc func goToLinePrompt(_ sender: Any?) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "指定行へ移動"
        alert.informativeText = "行番号（1〜\(lineIndex.count)）"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.stringValue = String(lineIndex.line(at: textView.selectedRange().location) + 1)
        alert.accessoryView = field
        alert.addButton(withTitle: "移動")
        alert.addButton(withTitle: "キャンセル")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .alertFirstButtonReturn, let n = Int(field.stringValue.trimmingCharacters(in: .whitespaces))
            else { return }
            self?.goToLine(n)
        }
    }

    @objc func setSaveEncoding(_ sender: NSMenuItem) {
        guard let doc, TextEncoding.all.indices.contains(sender.tag) else { return }
        changeEncoding(TextEncoding.all[sender.tag], doc: doc)
    }

    @objc func reopenWithEncoding(_ sender: NSMenuItem) {
        guard let doc, TextEncoding.all.indices.contains(sender.tag) else { return }
        if doc.isDocumentEdited {
            let alert = NSAlert()
            alert.messageText = "編集内容を破棄して開き直しますか？"
            alert.addButton(withTitle: "開き直す")
            alert.addButton(withTitle: "キャンセル")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        doc.reopen(with: TextEncoding.all[sender.tag])
    }

    @objc func setLineEnding(_ sender: NSMenuItem) {
        guard let doc, let le = LineEnding(rawValue: sender.tag) else { return }
        changeLineEnding(le, doc: doc)
    }

    @objc private func statusEncodingChanged(_ sender: NSPopUpButton) {
        guard let doc else { return }
        changeEncoding(TextEncoding.all[sender.indexOfSelectedItem], doc: doc)
    }

    @objc private func statusLineEndingChanged(_ sender: NSPopUpButton) {
        guard let doc, let le = LineEnding(rawValue: sender.indexOfSelectedItem) else { return }
        changeLineEnding(le, doc: doc)
    }

    private func changeEncoding(_ enc: TextEncoding, doc: Document) {
        guard enc != doc.textEncoding else { return }
        doc.textEncoding = enc
        doc.updateChangeCount(.changeDone)
        updateStatus()
    }

    private func changeLineEnding(_ le: LineEnding, doc: Document) {
        guard le != doc.lineEnding else { return }
        doc.lineEnding = le
        doc.updateChangeCount(.changeDone)
        updateStatus()
    }

    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(setSaveEncoding(_:)):
            item.state = TextEncoding.all.firstIndex(of: doc?.textEncoding ?? .utf8) == item.tag ? .on : .off
        case #selector(setLineEnding(_:)):
            item.state = doc?.lineEnding.rawValue == item.tag ? .on : .off
        case #selector(reopenWithEncoding(_:)):
            return doc?.fileURL != nil
        default:
            break
        }
        return true
    }
}
