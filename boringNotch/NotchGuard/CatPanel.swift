import AppKit
import SwiftUI

/// A cat drops out of the notch and swats. TabGuard closes the tabs on its own 1.2 s timer,
/// so the close never depends on this animation.
@MainActor
final class CatPanel {
    static let shared = CatPanel()
    static let runSeconds = 1.8

    private var panel: NSPanel?
    private var playing = false

    func play() {
        guard !playing,
              let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
        else { return }
        playing = true
        let notch = screen.safeAreaInsets.top
        let size = CGSize(width: 140, height: notch + 100)
        let p = panel ?? makePanel()
        panel = p
        p.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
                          width: size.width, height: size.height), display: false)
        p.contentView = NSHostingView(rootView: CatView(
            notchHeight: notch, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
        p.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.runSeconds) { [weak self] in
            self?.panel?.orderOut(nil)
            self?.panel?.contentView = nil
            self?.playing = false
        }
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.level = .mainMenu + 3
        p.collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]
        return p
    }
}

/// Drop (0-0.35 s), raise paw (0.85 s), swat (1.1 s, the close lands at 1.2 s), climb back (1.35 s).
private struct CatView: View {
    let notchHeight: CGFloat
    let reduceMotion: Bool

    @State private var down = false
    @State private var shown = false
    @State private var pawAngle = 0.0
    private let catHeight: CGFloat = 78

    var body: some View {
        cat
            .offset(y: reduceMotion || down ? notchHeight - 14 : -catHeight)
            .opacity(reduceMotion && !shown ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
            .onAppear(perform: run)
    }

    private func run() {
        if reduceMotion {
            withAnimation(.easeIn(duration: 0.25)) { shown = true }
            after(1.3) { withAnimation(.easeOut(duration: 0.3)) { shown = false } }
            return
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.62)) { down = true }
        after(0.85) { withAnimation(.easeOut(duration: 0.15)) { pawAngle = 28 } }
        after(1.1) { withAnimation(.easeIn(duration: 0.1)) { pawAngle = -65 } }
        after(1.25) { withAnimation(.easeOut(duration: 0.1)) { pawAngle = 0 } }
        after(1.35) { withAnimation(.easeIn(duration: 0.4)) { down = false } }
    }

    private func after(_ seconds: Double, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private var cat: some View {
        let fur = Color(red: 0.96, green: 0.64, blue: 0.35)
        let stripe = Color(red: 0.80, green: 0.45, blue: 0.20)
        let pink = Color(red: 0.98, green: 0.70, blue: 0.75)
        let ink = Color(white: 0.12)
        return ZStack {
            ForEach([(28.0, -14.0), (72.0, 14.0)], id: \.0) { x, tilt in
                Triangle().fill(fur).frame(width: 24, height: 26).rotationEffect(.degrees(tilt)).position(x: x, y: 16)
                Triangle().fill(pink).frame(width: 12, height: 14).rotationEffect(.degrees(tilt)).position(x: x, y: 20)
            }
            Ellipse().fill(fur).frame(width: 72, height: 56).position(x: 50, y: 44)
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(stripe).frame(width: 4, height: 10).position(x: 42 + CGFloat(i) * 8, y: 22)
            }
            ForEach([36.0, 64.0], id: \.self) { x in
                ZStack {
                    Circle().fill(ink).frame(width: 9, height: 9)
                    Circle().fill(.white).frame(width: 3, height: 3).offset(x: 1.5, y: -1.5)
                }
                .position(x: x, y: 42)
            }
            Triangle().fill(pink).frame(width: 8, height: 6).rotationEffect(.degrees(180)).position(x: 50, y: 51)
            Path { p in
                p.move(to: CGPoint(x: 44, y: 55))
                p.addQuadCurve(to: CGPoint(x: 50, y: 55), control: CGPoint(x: 47, y: 59))
                p.addQuadCurve(to: CGPoint(x: 56, y: 55), control: CGPoint(x: 53, y: 59))
            }
            .stroke(ink, lineWidth: 1.5)
            Path { p in
                for (y, dy) in [(50.0, -3.0), (54.0, 0.0), (58.0, 3.0)] {
                    p.move(to: CGPoint(x: 30, y: y)); p.addLine(to: CGPoint(x: 12, y: y + dy))
                    p.move(to: CGPoint(x: 70, y: y)); p.addLine(to: CGPoint(x: 88, y: y + dy))
                }
            }
            .stroke(ink.opacity(0.7), lineWidth: 1)
            ZStack(alignment: .top) {
                Capsule().fill(fur).frame(width: 16, height: 26)
                HStack(spacing: 2) { ForEach(0..<3, id: \.self) { _ in Circle().fill(pink).frame(width: 4, height: 4) } }
                    .padding(.top, 4)
            }
            .rotationEffect(.degrees(pawAngle), anchor: .bottom)
            .position(x: 86, y: 62)
        }
        .frame(width: 100, height: catHeight)
    }
}

private struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}
