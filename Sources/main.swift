import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMenu()
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }

    // MARK: - メニュー

    private func item(_ title: String, _ action: Selector?, _ key: String = "",
                      _ mods: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.tag = tag
        return i
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        top.submenu = menu
        return top
    }

    private func buildMenu() -> NSMenu {
        let main = NSMenu()

        main.addItem(submenu("丸秀", [
            item("丸秀について", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("丸秀を隠す", #selector(NSApplication.hide(_:)), "h"),
            item("ほかを隠す", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("すべてを表示", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("丸秀を終了", #selector(NSApplication.terminate(_:)), "q"),
        ]))

        let recent = submenu("最近使った項目を開く", [
            item("メニューを消去", #selector(NSDocumentController.clearRecentDocuments(_:))),
        ])
        main.addItem(submenu("ファイル", [
            item("新規作成", #selector(NSDocumentController.newDocument(_:)), "n"),
            item("開く…", #selector(NSDocumentController.openDocument(_:)), "o"),
            recent,
            .separator(),
            item("閉じる", #selector(NSWindow.performClose(_:)), "w"),
            item("上書き保存", #selector(NSDocument.save(_:)), "s"),
            item("名前を付けて保存…", #selector(NSDocument.saveAs(_:)), "s", [.command, .shift]),
            item("保存時の状態に戻す", #selector(NSDocument.revertToSaved(_:))),
            .separator(),
            item("ページ設定…", #selector(NSDocument.runPageLayout(_:)), "p", [.command, .shift]),
            item("印刷…", #selector(NSDocument.printDocument(_:)), "p"),
        ]))

        main.addItem(submenu("編集", [
            item("取り消し", Selector(("undo:")), "z"),
            item("やり直し", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("切り取り", #selector(NSText.cut(_:)), "x"),
            item("コピー", #selector(NSText.copy(_:)), "c"),
            item("貼り付け", #selector(NSText.paste(_:)), "v"),
            item("削除", #selector(NSText.delete(_:))),
            item("すべてを選択", #selector(NSText.selectAll(_:)), "a"),
        ]))

        main.addItem(submenu("検索", [
            item("検索…", #selector(showFind(_:)), "f"),
            item("置換…", #selector(showReplace(_:)), "r"),
            .separator(),
            item("下候補を検索", #selector(findNext(_:)), "g"),
            item("上候補を検索", #selector(findPrevious(_:)), "g", [.command, .shift]),
            item("選択範囲を検索文字列に", #selector(useSelectionForFind(_:)), "e"),
            .separator(),
            item("指定行へ移動…", #selector(EditorWindowController.goToLinePrompt(_:)), "j"),
        ]))

        main.addItem(submenu("表示", [
            item("改行・タブ・全角空白を表示", #selector(toggleInvisibles(_:)), "i", [.command, .option]),
            item("行番号を表示", #selector(toggleLineNumbers(_:)), "l", [.command, .option]),
            item("ルーラーを表示", #selector(toggleRuler(_:)), "r", [.command, .option]),
            item("ウィンドウ幅で折り返す", #selector(toggleWrap(_:)), "w", [.command, .option]),
            .separator(),
            submenu("タブ幅", [2, 4, 8].map { item("\($0) 桁", #selector(setTabWidth(_:)), tag: $0) }),
            .separator(),
            item("文字を大きく", #selector(biggerFont(_:)), "+"),
            item("文字を小さく", #selector(smallerFont(_:)), "-"),
            item("標準の大きさ", #selector(resetFont(_:)), "0"),
        ]))

        let encItems = { (action: Selector) in
            TextEncoding.all.enumerated().map { self.item($0.element.name, action, tag: $0.offset) }
        }
        main.addItem(submenu("エンコード", [
            submenu("保存する文字コード", encItems(#selector(EditorWindowController.setSaveEncoding(_:)))),
            submenu("改行コード", LineEnding.allCases.map {
                item($0.name, #selector(EditorWindowController.setLineEnding(_:)), tag: $0.rawValue)
            }),
            .separator(),
            submenu("文字コードを指定して開き直す", encItems(#selector(EditorWindowController.reopenWithEncoding(_:)))),
        ]))

        let window = submenu("ウインドウ", [
            item("しまう", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("拡大／縮小", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("前のタブを表示", #selector(NSWindow.selectPreviousTab(_:)), "{", [.command, .shift]),
            item("次のタブを表示", #selector(NSWindow.selectNextTab(_:)), "}", [.command, .shift]),
            .separator(),
            item("すべてを手前に移動", #selector(NSApplication.arrangeInFront(_:))),
        ])
        main.addItem(window)
        NSApp.windowsMenu = window.submenu

        return main
    }

    // MARK: - 検索

    @objc func showFind(_ sender: Any?) { FindPanel.shared.show() }
    @objc func showReplace(_ sender: Any?) { FindPanel.shared.show(focusReplace: true) }
    @objc func findNext(_ sender: Any?) { FindPanel.shared.findNext(sender) }
    @objc func findPrevious(_ sender: Any?) { FindPanel.shared.findPrevious(sender) }
    @objc func useSelectionForFind(_ sender: Any?) { FindPanel.shared.useSelectionForFind() }

    // MARK: - 表示設定

    @objc func toggleInvisibles(_ sender: Any?) { Prefs.showInvisibles.toggle() }
    @objc func toggleLineNumbers(_ sender: Any?) { Prefs.showLineNumbers.toggle() }
    @objc func toggleRuler(_ sender: Any?) { Prefs.showRuler.toggle() }
    @objc func toggleWrap(_ sender: Any?) { Prefs.wrap.toggle() }
    @objc func setTabWidth(_ sender: NSMenuItem) { Prefs.tabWidth = sender.tag }
    @objc func biggerFont(_ sender: Any?) { Prefs.fontSize += 1 }
    @objc func smallerFont(_ sender: Any?) { Prefs.fontSize -= 1 }
    @objc func resetFont(_ sender: Any?) { Prefs.fontSize = 14 }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleInvisibles(_:)): item.state = Prefs.showInvisibles ? .on : .off
        case #selector(toggleLineNumbers(_:)): item.state = Prefs.showLineNumbers ? .on : .off
        case #selector(toggleRuler(_:)): item.state = Prefs.showRuler ? .on : .off
        case #selector(toggleWrap(_:)): item.state = Prefs.wrap ? .on : .off
        case #selector(setTabWidth(_:)): item.state = Prefs.tabWidth == item.tag ? .on : .off
        case #selector(findNext(_:)), #selector(findPrevious(_:)), #selector(useSelectionForFind(_:)):
            return NSApp.mainWindow?.windowController is EditorWindowController
        default: break
        }
        return true
    }
}

// 最初に作ったインスタンスが NSDocumentController.shared になる
_ = DocumentController()
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
