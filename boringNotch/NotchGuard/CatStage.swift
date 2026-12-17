import AppKit
import FocusCore
import SceneKit

/// Full-screen, click-through overlay where the 3D cat walks to a target, swats, and walks back off.
/// Callers close the tab or quit Spotify on their own timer at the returned swat time, never on the animation.
@MainActor
final class CatStage {
    static let shared = CatStage()
    /// The swatting paw lands this far right of the cat's centre, so the cat stops short of the target.
    static let pawReach = 14.0
    /// Height the cat needs above the surface it walks on (it is ~95 pt tall; its ears may overlap the menu bar).
    static let headroom = 70.0

    private var panel: NSPanel?
    private var view: SCNView?
    private let cat = CatModel()
    private var script: CatScript?
    private var startedAt = 0.0
    private var ticker: Timer?

    var isRunning: Bool { script != nil }

    /// Starts a run toward `target` (global AppKit points: x = where the paw lands, y = the surface walked on).
    /// Returns seconds until the swat lands, or nil while another run is playing.
    func play(toward target: CGPoint) -> TimeInterval? {
        guard script == nil else { return nil }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return 0 }   // no animation: act at once
        let screen = NSScreen.screens.first { $0.frame.contains(target) } ?? NSScreen.main ?? NSScreen.screens[0]
        let f = screen.frame
        let s = CatScript(targetX: target.x - f.minX - Self.pawReach, screenMinX: 0, screenMaxX: f.width)
        script = s

        let (p, v) = ensureStage()
        p.setFrame(f, display: false)
        v.frame = NSRect(origin: .zero, size: f.size)
        if let camera = v.pointOfView {
            camera.camera?.orthographicScale = Double(f.height / 2)
            camera.position = SCNVector3(f.width / 2, f.height / 2, 400)
        }
        // A full-height window's top edge sits under the menu bar with no room above it: stand on the tab strip instead.
        let surface = min(target.y, screen.visibleFrame.maxY - Self.headroom)
        cat.root.position = SCNVector3(CGFloat(s.startX), surface - f.minY, 0)
        cat.apply(s.pose(at: 0), time: 0)
        startedAt = CACurrentMediaTime()
        p.orderFrontRegardless()
        v.isPlaying = true
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        return s.swatTime
    }

    /// Where to walk when the target window can't be found: under the menu bar, mid-screen.
    static func fallbackTarget() -> CGPoint {
        let s = NSScreen.main ?? NSScreen.screens[0]
        return CGPoint(x: s.frame.midX, y: s.visibleFrame.maxY)
    }

    private func tick() {
        guard let s = script else { return }
        let t = CACurrentMediaTime() - startedAt
        let pose = s.pose(at: t)
        cat.root.position.x = CGFloat(pose.x)
        cat.apply(pose, time: t)
        if t >= s.duration { finish() }
    }

    private func finish() {
        ticker?.invalidate(); ticker = nil
        view?.isPlaying = false
        panel?.orderOut(nil)
        script = nil
    }

    private func ensureStage() -> (NSPanel, SCNView) {
        if let panel, let view { return (panel, view) }
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.level = .mainMenu + 2   // above app windows, below the notch (.mainMenu + 3)
        p.collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]

        let v = SCNView(frame: .zero, options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue])
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.rendersContinuously = true
        v.scene = makeScene()
        v.pointOfView = v.scene?.rootNode.childNode(withName: "camera", recursively: false)
        p.contentView = v
        panel = p; view = v
        return (p, v)
    }

    private func makeScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.zNear = 1; camera.zFar = 1000
        camera.wantsHDR = false
        let camNode = SCNNode(); camNode.name = "camera"; camNode.camera = camera
        scene.rootNode.addChildNode(camNode)

        func light(_ type: SCNLight.LightType, _ hex: UInt32, _ intensity: CGFloat, dir: SCNVector3? = nil) {
            let l = SCNLight(); l.type = type; l.intensity = intensity
            l.color = NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
            let n = SCNNode(); n.light = l
            if let dir { n.position = dir; n.look(at: SCNVector3(0, 0, 0)) }
            scene.rootNode.addChildNode(n)
        }
        light(.ambient, 0xfff4e6, 700)
        light(.directional, 0xffffff, 1800, dir: SCNVector3(-120, 200, 260))   // warm key from top-left-front
        light(.directional, 0x9cc4ff, 900, dir: SCNVector3(160, 80, -200))     // cool rim from behind
        scene.rootNode.addChildNode(cat.root)
        return scene
    }
}

enum WindowFrames {
    /// Frontmost normal window of the app, in global AppKit points. Bounds need no Screen Recording permission.
    static func front(of bundleID: String) -> CGRect? {
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).map(\.processIdentifier))
        guard !pids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        for w in list {   // front to back
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String], let r = CGRect(dictionaryRepresentation: b as! CFDictionary),
                  r.height > 120
            else { continue }
            return CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
        }
        return nil
    }
}
