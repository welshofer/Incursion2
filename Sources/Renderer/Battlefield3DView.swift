import AppKit
import RealityKit
import SwiftUI

struct Battlefield3DView: View {
    let sceneMode: TankArenaSceneMode
    let localPlayerIndex: Int
    let classSelections: [Int: TankClass]?
    let humanPlayerIndices: Set<Int>?
    let randomSeed: UInt64
    let onMatchEnded: (TankArenaSnapshot) -> Void
    let onMatchSnapshotUpdated: (TankArenaSnapshot) -> Void
    let menuPresented: Bool
    @State private var session: Battlefield3DSession?
    @State private var failure: String?
    @State private var hudSnapshot: TankArenaSnapshot?
    @State private var mapMemory = TankArenaFogOfWarModel()
    @ObservedObject private var settings = TankArenaRuntimeSettings.shared

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                RealityView { content in
                    do {
                        let driver = try Battlefield3DSession(mode: sceneMode, localPlayerIndex: localPlayerIndex,
                            classSelections: classSelections, humanPlayerIndices: humanPlayerIndices, randomSeed: randomSeed)
                        driver.onMatchEnded = onMatchEnded
                        driver.onMatchSnapshotUpdated = { snapshot in
                            hudSnapshot = snapshot
                            mapMemory.ingest(snapshot, playerIndex: localPlayerIndex)
                            onMatchSnapshotUpdated(snapshot)
                        }
                        driver.viewport = geometry.size
                        session = driver
                        try await driver.load()
                        try Task.checkCancellation()
                        content.camera = .virtual
                        content.renderingEffects.motionBlur = .disabled
                        content.renderingEffects.depthOfField = .disabled
                        content.renderingEffects.cameraGrain = .disabled
                        content.renderingEffects.antialiasing = .none
                        content.renderingEffects.dynamicRange = .standard
                        content.add(driver.world.root)
                        #if DEBUG
                        driver.projectionDiagnostic = { [weak driver] screen in
                            guard let driver else { return "session stopped" }
                            let aim = driver.world.camera.groundPoint(screen: screen, viewport: driver.viewport, planeHeight: Battlefield3DAiming.firingHeight)
                            let projected = driver.world.camera.screenPoint(world: aim, viewport: driver.viewport, planeHeight: Battlefield3DAiming.firingHeight)
                            let error = hypot(projected.x - screen.x, projected.y - screen.y)
                            return "pointer=\(screen), viewport=\(driver.viewport), projected=\(projected), errorPoints=\(error)"
                        }
                        #endif
                        driver.subscription = content.subscribe(to: SceneEvents.Update.self) { [weak driver] event in
                            Task { @MainActor in driver?.step(delta: event.deltaTime) }
                        }
                    } catch is CancellationError {
                        session?.stop()
                    } catch {
                        session?.stop(); failure = error.localizedDescription
                    }
                } placeholder: {
                    ZStack { Color.black; ProgressView("Preparing River Valley…").tint(.white) }
                }
                Battlefield3DInput(session: session, menuPresented: menuPresented)
                if settings.showMinimap, let snapshot = hudSnapshot {
                    tacticalMap(snapshot).frame(width: 150, height: 150).padding(20).allowsHitTesting(false)
                }
                if let failure {
                    ContentUnavailableView("Couldn’t load the battlefield", systemImage: "exclamationmark.triangle", description: Text(failure))
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.9))
                }
            }
            .onChange(of: geometry.size) { _, size in session?.viewport = size }
        }
        .background(.black)
        .onDisappear { session?.stop() }
    }

    private func tacticalMap(_ snapshot: TankArenaSnapshot) -> some View {
        Canvas { context, size in
            let width = Int(snapshot.arenaSize.x), height = Int(snapshot.arenaSize.y)
            let sx = size.width / Double(width), sy = size.height / Double(height)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.88)))
            for index in mapMemory.discoveredTileIndices {
                let type = mapMemory.rememberedTerrain[index]
                let color: Color = type == .water ? .cyan : (type.blocksSight ? .gray : .green)
                let rect = CGRect(x: Double(index % width) * sx, y: Double(height - 1 - index / width) * sy, width: sx + 0.2, height: sy + 0.2)
                context.fill(Path(rect), with: .color(color.opacity(mapMemory.visibleTileIndices.contains(index) ? 0.55 : 0.20)))
            }
            for tank in snapshot.tanks where tank.isAlive {
                let x: Double = tank.position.x * Double(sx) - 2
                let y: Double = (Double(height) - tank.position.y) * Double(sy) - 2
                let rect = CGRect(x: x, y: y, width: 4, height: 4)
                context.fill(Path(ellipseIn: rect), with: .color(tank.playerIndex == localPlayerIndex ? .white : .red))
            }
        }
        .clipShape(.rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.3)))
        .accessibilityLabel("Tactical map showing explored ground and visible tanks")
    }
}

private struct Battlefield3DInput: NSViewRepresentable {
    let session: Battlefield3DSession?
    let menuPresented: Bool
    func makeNSView(context: Context) -> InputView { InputView() }
    func updateNSView(_ view: InputView, context: Context) {
        view.session = session; session?.inputView = view
        if menuPresented { session?.clearInput() }
        if view.menuWasPresented && !menuPresented { view.window?.makeFirstResponder(view) }
        view.menuWasPresented = menuPresented
    }
    final class InputView: NSView {
        weak var session: Battlefield3DSession?
        var menuWasPresented = false
        private var tracking: NSTrackingArea?
        override var acceptsFirstResponder: Bool { true }
        override var isFlipped: Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
        override func viewDidMoveToWindow() {
            NotificationCenter.default.removeObserver(self)
            guard let window else { session?.clearInput(); return }
            window.acceptsMouseMovedEvents = true; window.makeFirstResponder(self)
            NotificationCenter.default.addObserver(self, selector: #selector(windowResigned), name: NSWindow.didResignKeyNotification, object: window)
        }
        @objc private func windowResigned() { session?.clearInput() }
        deinit { NotificationCenter.default.removeObserver(self) }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
            addTrackingArea(area); tracking = area
        }
        override func mouseMoved(with event: NSEvent) { session?.pointer = convert(event.locationInWindow, from: nil) }
        override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self); mouseMoved(with: event)
            session?.mouseFiring = true; session?.firePressed = true
        }
        override func mouseUp(with event: NSEvent) { mouseMoved(with: event); session?.mouseFiring = false }
        override func scrollWheel(with event: NSEvent) {
            guard let session else { return }
            session.world.camera.width = min(36, max(14, session.world.camera.width + Float(event.scrollingDeltaY) * 0.08))
        }
        override func keyDown(with event: NSEvent) {
            switch event.keyCode {
            case 49: session?.keys.insert(49); if !event.isARepeat { session?.firePressed = true }
            case 13, 0, 1, 2, 123, 124: session?.keys.insert(event.keyCode)
            case 14: if !event.isARepeat { session?.abilityPressed = true }
            case 46: if !event.isARepeat { session?.minePressed = true }
            case 48: if !event.isARepeat { TankArenaRuntimeSettings.shared.showMinimap.toggle() }
            case 53: if !event.isARepeat { TankArenaRuntimeSettings.shared.menuPresented.toggle(); session?.clearInput() }
            default: super.keyDown(with: event)
            }
        }
        override func keyUp(with event: NSEvent) { session?.keys.remove(event.keyCode) }
        override func resignFirstResponder() -> Bool { session?.clearInput(); return super.resignFirstResponder() }
    }
}
