import AppKit

@objc(Document)
final class Document: NSDocument {
    var text = ""
    var textEncoding = TextEncoding.utf8
    var lineEnding = LineEnding.lf

    var editor: EditorWindowController? { windowControllers.first as? EditorWindowController }

    // 秀丸と同じく「保存したときだけ保存」。自動保存・バージョン管理はしない
    override class var autosavesInPlace: Bool { false }

    override func makeWindowControllers() {
        addWindowController(EditorWindowController(document: self))
    }

    override func read(from data: Data, ofType typeName: String) throws {
        let (enc, raw) = TextEncoding.detect(data)
        textEncoding = enc
        lineEnding = LineEnding.detect(raw)
        text = LineEnding.normalize(raw)
        editor?.load(text: text)
    }

    override func data(ofType typeName: String) throws -> Data {
        var s = editor?.textView.string ?? text
        if lineEnding != .lf {
            s = s.replacingOccurrences(of: "\n", with: lineEnding.string)
        }
        guard let data = textEncoding.encode(s) else {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteInapplicableStringEncodingError, userInfo: [
                NSLocalizedDescriptionKey: "\(textEncoding.name) で表せない文字が含まれているため保存できません。",
                NSLocalizedRecoverySuggestionErrorKey: "「エンコード」メニューで UTF-8 などに変更してから保存してください。",
            ])
        }
        return data
    }

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        savePanel.allowsOtherFileTypes = true
        savePanel.isExtensionHidden = false
        return true
    }

    override func printOperation(withSettings printSettings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        guard let tv = editor?.textView else { throw CocoaError(.featureUnsupported) }
        return NSPrintOperation(view: tv, printInfo: printInfo)
    }

    /// 指定した文字コードでファイルを読み直す
    func reopen(with enc: TextEncoding) {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { NSSound.beep(); return }
        guard let raw = enc.decode(data) else {
            let alert = NSAlert()
            alert.messageText = "\(enc.name) として読み込めませんでした。"
            alert.runModal()
            return
        }
        textEncoding = enc
        lineEnding = LineEnding.detect(raw)
        text = LineEnding.normalize(raw)
        editor?.load(text: text)
        undoManager?.removeAllActions()
        updateChangeCount(.changeCleared)
    }
}

final class DocumentController: NSDocumentController {
    override func documentClass(forType typeName: String) -> AnyClass? { Document.self }
}
