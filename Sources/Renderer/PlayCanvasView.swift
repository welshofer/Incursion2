import AppKit
import SpriteKit
import SwiftUI

enum PlayCanvasMode: String, CaseIterable {
    case rtsMap
    case tankArenaPrototype
}

final class PlaySKView: SKView {
    override var acceptsFirstResponder: Bool {
        true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        window?.makeFirstResponder(self)
    }

    /// Re-assert first responder if lost (SwiftUI overlay re-renders can steal focus)
    func ensureFirstResponder() {
        guard let window, window.firstResponder !== self else { return }
        window.makeFirstResponder(self)
    }

    private var mouseTracking: NSTrackingArea?
    private var menuWasPresented = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let mouseTracking { removeTrackingArea(mouseTracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        mouseTracking = area
    }

    func syncMenuFocus(_ presented: Bool) {
        if menuWasPresented && !presented { window?.makeFirstResponder(self) }
        if presented { (scene as? TankArenaScene)?.clearKeyStates() }
        menuWasPresented = presented
    }

    override func keyDown(with event: NSEvent) {
        if let scene = scene as? PlayScene, scene.handleKeyDown(event) {
            return
        }
        if let scene = scene as? TankArenaScene, scene.handleKeyDown(event) {
            return
        }

        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if let scene = scene as? TankArenaScene, scene.handleKeyUp(event) {
            return
        }
        super.keyUp(with: event)
    }

    override func resignFirstResponder() -> Bool {
        if let scene = scene as? TankArenaScene {
            scene.clearKeyStates()
        }
        return super.resignFirstResponder()
    }
}

struct PlayCanvasView: NSViewRepresentable {
    var map: RTSMap
    var mode: PlayCanvasMode = .tankArenaPrototype
    var sessionID: UUID = UUID()
    var sceneMode: TankArenaSceneMode = .solo
    var localPlayerIndex: Int = 1
    var classSelections: [Int: TankClass]?
    var humanPlayerIndices: Set<Int>?
    var randomSeed: UInt64 = 0xC0FFEE
    var onMatchEnded: ((TankArenaSnapshot) -> Void)?
    var onMatchSnapshotUpdated: ((TankArenaSnapshot) -> Void)?
    var menuPresented = false

    func makeNSView(context _: Context) -> PlaySKView {
        let skView = PlaySKView(frame: .zero)
        skView.ignoresSiblingOrder = true
        skView.showsFPS = false
        skView.showsNodeCount = false

        presentSceneIfNeeded(in: skView)

        return skView
    }

    func updateNSView(_ nsView: PlaySKView, context _: Context) {
        presentSceneIfNeeded(in: nsView)
        nsView.syncMenuFocus(menuPresented)
        if let scene = nsView.scene as? PlayScene {
            scene.sync(map: map)
        }
    }

    static func dismantleNSView(_ nsView: PlaySKView, coordinator: ()) {
        nsView.presentScene(nil)
    }

    private func presentSceneIfNeeded(in skView: PlaySKView) {
        switch mode {
        case .rtsMap:
            if let scene = skView.scene as? PlayScene {
                scene.sync(map: map)
                return
            }

            let scene = PlayScene(size: CGSize(width: 1200, height: 900))
            skView.presentScene(scene)
            scene.sync(map: map)
        case .tankArenaPrototype:
            if let scene = skView.scene as? TankArenaScene, scene.sessionID == sessionID {
                scene.onMatchEnded = onMatchEnded
                scene.onMatchSnapshotUpdated = onMatchSnapshotUpdated
                return
            }
            skView.presentScene(nil)
            let scene = TankArenaScene(
                size: CGSize(width: 1600, height: 1000),
                sessionID: sessionID,
                mode: sceneMode,
                localPlayerIndex: localPlayerIndex,
                classSelections: classSelections,
                humanPlayerIndices: humanPlayerIndices,
                randomSeed: randomSeed
            )
            scene.onMatchEnded = onMatchEnded
            scene.onMatchSnapshotUpdated = onMatchSnapshotUpdated
            skView.presentScene(scene)
        }
    }
}
