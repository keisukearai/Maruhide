import AppKit

/// 論理行の先頭オフセット（UTF-16）一覧。行番号・桁計算に使う
final class LineIndex {
    private(set) var starts: [Int] = [0]
    var count: Int { starts.count }

    func rebuild(_ s: NSString) {
        var r = [0]
        let len = s.length
        let chunk = 65536
        var buf = [unichar](repeating: 0, count: chunk)
        var pos = 0
        while pos < len {
            let n = min(chunk, len - pos)
            s.getCharacters(&buf, range: NSRange(location: pos, length: n))
            for i in 0..<n where buf[i] == 10 { r.append(pos + i + 1) }
            pos += n
        }
        starts = r
    }

    /// 編集された部分だけ直す（全文を数え直さない）。
    /// r は編集後の本文での範囲、d は長さの増減。編集前の範囲は [r.location, r.location + r.length - d)
    func applyEdit(_ s: NSString, editedRange r: NSRange, delta d: Int) {
        let oldEnd = NSMaxRange(r) - d
        // 編集前の範囲にあった改行の次の行頭（r.location より後、oldEnd 以下）を取り除く
        let lo = firstIndex(after: r.location)
        var hi = lo
        while hi < starts.count && starts[hi] <= oldEnd { hi += 1 }

        var added: [Int] = []
        if r.length > 0 {
            var buf = [unichar](repeating: 0, count: r.length)
            s.getCharacters(&buf, range: r)
            for i in 0..<r.length where buf[i] == 10 { added.append(r.location + i + 1) }
        }
        if d != 0 {
            for i in hi..<starts.count { starts[i] += d }
        }
        starts.replaceSubrange(lo..<hi, with: added)
    }

    /// starts[i] > offset となる最初の i
    private func firstIndex(after offset: Int) -> Int {
        var lo = 0, hi = starts.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if starts[mid] > offset { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    /// offset を含む行（0 始まり）
    func line(at offset: Int) -> Int {
        var lo = 0, hi = starts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if starts[mid] <= offset { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }
}

/// 改行（↓）・タブ（›）・全角空白（□）を描くレイアウトマネージャ
final class InvisibleLayoutManager: NSLayoutManager {
    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard Prefs.showInvisibles, let storage = textStorage, let tc = textContainers.first else { return }
        // storage.string は呼ぶたびに全文をコピーするので、コピーしない mutableString を使う
        let ns = storage.mutableString
        let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let font = Prefs.font
        let markFont = NSFont(name: font.fontName, size: font.pointSize * 0.85) ?? font

        for i in charRange.location..<NSMaxRange(charRange) {
            let c = ns.character(at: i)
            guard c == 10 || c == 9 || c == 0x3000 else { continue }
            let g = glyphIndexForCharacter(at: i)
            let lineRect = lineFragmentRect(forGlyphAt: g, effectiveRange: nil)
            var r = boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: tc)
            r.origin.x += origin.x
            r.origin.y = lineRect.minY + origin.y
            r.size.height = lineRect.height

            switch c {
            case 10:
                drawMark("↓", in: r, font: markFont, color: Theme.newlineMark)
            case 9:
                drawMark("›", in: r, font: markFont, color: Theme.tabMark)
            default:
                let w = max(r.width, font.pointSize) - 4
                let h = min(font.pointSize, r.height) - 4
                let box = NSRect(x: r.minX + 2, y: r.midY - h / 2, width: w, height: h)
                Theme.zenkakuMark.setStroke()
                let p = NSBezierPath(rect: box.insetBy(dx: 0.5, dy: 0.5))
                p.lineWidth = 1
                p.stroke()
            }
        }
    }

    private func drawMark(_ s: String, in r: NSRect, font: NSFont, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (s as NSString).size(withAttributes: attrs)
        (s as NSString).draw(at: NSPoint(x: r.minX + 1, y: r.midY - size.height / 2), withAttributes: attrs)
    }
}

/// カーソル行の下線と [EOF] を描くテキストビュー
final class EditorTextView: NSTextView {
    weak var editor: EditorWindowController?

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let editor else { return }
        let lineRect = editor.lineFragmentRect(forCharacterAt: selectedRange().location)
        let y = lineRect.maxY + textContainerOrigin.y - 0.5
        Theme.caretLine.setStroke()
        let p = NSBezierPath()
        p.move(to: NSPoint(x: visibleRect.minX, y: y))
        p.line(to: NSPoint(x: visibleRect.maxX, y: y))
        p.lineWidth = 1
        p.stroke()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard Prefs.showInvisibles, let editor else { return }
        let pt = editor.endOfTextPoint()
        let font = Prefs.font
        let markFont = NSFont(name: font.fontName, size: font.pointSize * 0.8) ?? font
        let attrs: [NSAttributedString.Key: Any] = [.font: markFont, .foregroundColor: Theme.eofMark]
        let size = ("[EOF]" as NSString).size(withAttributes: attrs)
        ("[EOF]" as NSString).draw(at: NSPoint(x: pt.x + 2, y: pt.y - size.height / 2), withAttributes: attrs)
    }
}

/// 左端の行番号
final class LineNumberRuler: NSRulerView {
    weak var editor: EditorWindowController?

    init(scrollView: NSScrollView, editor: EditorWindowController) {
        self.editor = editor
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clipsToBounds = true
        reservedThicknessForMarkers = 0
        reservedThicknessForAccessoryView = 0
        updateThickness()
    }

    required init(coder: NSCoder) { fatalError() }

    private var labelFont: NSFont {
        let f = Prefs.font
        return NSFont(name: f.fontName, size: max(f.pointSize - 2, 9)) ?? f
    }

    /// 行番号を隠しているときは太さ 0（ルーラーは片方だけ消せないため）
    func updateThickness() {
        let digits = max(String(editor?.lineIndex.count ?? 1).count, 3)
        let w = ("0" as NSString).size(withAttributes: [.font: labelFont]).width
        let t = Prefs.showLineNumbers ? ceil(CGFloat(digits) * w + 14) : 0
        if ruleThickness != t { ruleThickness = t }
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        Theme.gutter.setFill()
        bounds.fill()
        Theme.border.setFill()
        NSRect(x: bounds.maxX - 1, y: rect.minY, width: 1, height: rect.height).fill()

        guard let editor, let tv = editor.textView as NSTextView?,
              let lm = tv.layoutManager, let tc = tv.textContainer else { return }
        let ns = editor.buffer
        let idx = editor.lineIndex
        let glyphRange = lm.glyphRange(forBoundingRect: tv.visibleRect, in: tc)
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let caretLine = idx.line(at: tv.selectedRange().location)
        let font = labelFont
        let bold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)

        var line = idx.line(at: charRange.location)
        while line < idx.count {
            let start = idx.starts[line]
            if start > NSMaxRange(charRange) { break }
            let lineRect = start >= ns.length
                ? editor.lineFragmentRect(forCharacterAt: ns.length)
                : lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: start), effectiveRange: nil)
            let y = convert(NSPoint(x: 0, y: lineRect.minY + tv.textContainerOrigin.y), from: tv).y
            let isCaret = line == caretLine
            let attrs: [NSAttributedString.Key: Any] = [
                .font: isCaret ? bold : font,
                .foregroundColor: isCaret ? Theme.gutterCurrent : Theme.gutterText,
            ]
            let label = String(line + 1) as NSString
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: bounds.maxX - 7 - size.width, y: y + (lineRect.height - size.height) / 2),
                       withAttributes: attrs)
            if start >= ns.length { break }
            line += 1
        }
    }
}

/// 上端の桁ルーラー（カーソル桁をハイライト）
final class ColumnRuler: NSRulerView {
    weak var editor: EditorWindowController?

    init(scrollView: NSScrollView, editor: EditorWindowController) {
        self.editor = editor
        super.init(scrollView: scrollView, orientation: .horizontalRuler)
        clipsToBounds = true
        reservedThicknessForMarkers = 0
        reservedThicknessForAccessoryView = 0
        ruleThickness = 18
    }

    required init(coder: NSCoder) { fatalError() }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        Theme.ruler.setFill()
        bounds.fill()
        Theme.border.setFill()
        NSRect(x: rect.minX, y: bounds.maxY - 1, width: rect.width, height: 1).fill()

        guard let editor, let tv = editor.textView as NSTextView?, let tc = tv.textContainer else { return }
        let cw = editor.charWidth
        let originX = convert(NSPoint(x: tv.textContainerOrigin.x + tc.lineFragmentPadding, y: 0), from: tv).x

        // カーソル桁
        let caretX = convert(NSPoint(x: editor.caretX() + tv.textContainerOrigin.x, y: 0), from: tv).x
        Theme.rulerCaret.setFill()
        NSRect(x: caretX, y: 0, width: cw, height: bounds.height - 1).fill()

        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular),
            .foregroundColor: Theme.rulerTick,
        ]
        let first = max(0, Int(floor((rect.minX - originX) / cw)))
        let last = max(first, Int(ceil((rect.maxX - originX) / cw)))
        Theme.rulerTick.setFill()
        let h = bounds.height - 1
        for c in first...last {
            let x = floor(originX + CGFloat(c) * cw)
            let tick: CGFloat = c % 10 == 0 ? h : (c % 5 == 0 ? h * 0.5 : h * 0.25)
            NSRect(x: x, y: h - tick, width: 1, height: tick).fill()
            if c % 10 == 0 {
                (String(c) as NSString).draw(at: NSPoint(x: x + 2, y: 0), withAttributes: labelAttrs)
            }
        }
    }
}
