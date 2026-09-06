import AppKit
import SpriteKit
import SwiftUI

final class EditorSKView: SKView {
    override var acceptsFirstResponder: Bool {
        true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        guard let scene = scene as? EditorScene else {
            super.keyDown(with: event)
            return
        }

        let deleteKeyCodes: Set<UInt16> = [51, 117]
        if deleteKeyCodes.contains(event.keyCode), scene.handleDeleteKey() {
            return
        }

        super.keyDown(with: event)
    }
}

struct EditorCanvasView: NSViewRepresentable {
    @ObservedObject var document: RTSMapDocument
    @ObservedObject var editorState: EditorState
    var undoManager: UndoManager?

    func makeNSView(context _: Context) -> EditorSKView {
        let skView = EditorSKView(frame: .zero)
        skView.ignoresSiblingOrder = true
        skView.showsFPS = false
        skView.showsNodeCount = false

        let scene = EditorScene(size: CGSize(width: 1200, height: 900))
        skView.presentScene(scene)
        scene.sync(document: document, editorState: editorState, undoManager: undoManager)

        return skView
    }

    func updateNSView(_ nsView: EditorSKView, context _: Context) {
        guard let scene = nsView.scene as? EditorScene else { return }
        scene.sync(document: document, editorState: editorState, undoManager: undoManager)
    }
}
