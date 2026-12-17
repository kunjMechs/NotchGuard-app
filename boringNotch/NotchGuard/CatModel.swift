import AppKit
import FocusCore
import SceneKit

/// Original 3D cat built from SceneKit primitives (port of the approved three.js mockup).
/// Faces +z, feet at y = 0, about 95 points tall.
final class CatModel {
    let root = SCNNode()
    private let rig = SCNNode(), body = SCNNode(), head = SCNNode(), mouth = SCNNode()
    private var legFL = SCNNode(), legFR = SCNNode(), legBL = SCNNode(), legBR = SCNNode()
    private var tailSegments: [SCNNode] = []
    private var eyes: [SCNNode] = []

    private static func material(_ hex: UInt32, roughness: Double) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                                     blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        m.roughness.contents = roughness
        m.metalness.contents = 0.0
        return m
    }
    private let fur = material(0xf2903c, roughness: 0.7), cream = material(0xfbe7cb, roughness: 0.8)
    private let pink = material(0xf39aa6, roughness: 0.6), stripe = material(0xc25a18, roughness: 0.75)
    private let white = material(0xffffff, roughness: 0.25), iris = material(0xe0a032, roughness: 0.3)
    private let black = material(0x140c08, roughness: 0.2)

    init() {
        root.addChildNode(rig)
        buildBody(); buildLegs(); buildTail(); buildHead()
    }

    // MARK: pose

    func apply(_ p: CatScript.Pose, time t: Double) {
        let walk = p.walking ? 1.0 : 0.0
        let ph = t * 10, s = sin(ph) * walk
        root.eulerAngles = v(0.22, p.facing * 1.05, 0)          // slight top-down tilt for depth
        rig.position = v(0, abs(cos(ph)) * 2.2 * walk - p.sit * 4, 0)
        body.eulerAngles = v(-p.sit * 0.28, 0, 0)
        legFL.eulerAngles = v(s * 0.7, 0, 0)
        legBR.eulerAngles = v(s * 0.6 - p.sit * 1.2, 0, 0)
        legBL.eulerAngles = v(-s * 0.6 - p.sit * 1.2, 0, 0)
        legFR.eulerAngles = v(-s * 0.7 - p.paw * 0.3, 0, p.paw * 0.95)   // swing up beside the cheek
        legFR.scale = v(1, 1 + p.paw * 0.22, 1)
        head.eulerAngles = walk > 0 ? v(sin(ph * 2) * 0.04, -0.25 * p.facing, 0)
                                    : v(-p.sit * 0.08, p.paw > 0 ? 0.12 : 0, p.paw > 0 ? 0.1 : 0)
        for (i, seg) in tailSegments.enumerated() { seg.eulerAngles = v(-0.32, 0, sin(t * 3 - Double(i) * 0.5) * 0.12) }
        let blink = p.happy || t.truncatingRemainder(dividingBy: 2.9) < 0.12
        for e in eyes { e.scale = v(1, blink ? 0.12 : 1, 1) }
        mouth.scale = p.happy ? v(1.5, 1.5, 1.5) : v(1, 1, 1)
    }

    // MARK: build

    private func v(_ x: Double, _ y: Double, _ z: Double) -> SCNVector3 { SCNVector3(CGFloat(x), CGFloat(y), CGFloat(z)) }

    private func sphere(_ r: Double, _ m: SCNMaterial, scale: (Double, Double, Double) = (1, 1, 1),
                        at p: (Double, Double, Double) = (0, 0, 0)) -> SCNNode {
        let g = SCNSphere(radius: CGFloat(r)); g.segmentCount = 40; g.materials = [m]
        let n = SCNNode(geometry: g)
        n.scale = v(scale.0, scale.1, scale.2); n.position = v(p.0, p.1, p.2)
        return n
    }

    private func buildBody() {
        rig.addChildNode(body)
        body.addChildNode(sphere(19, fur, scale: (1, 0.92, 1.25), at: (0, 22, -2)))
        body.addChildNode(sphere(12, cream, scale: (1, 1.1, 0.6), at: (0, 22, 17)))
        for i in -1...1 { body.addChildNode(sphere(4, stripe, scale: (3.3, 0.5, 1.2), at: (0, 38.5, -8 + Double(i) * 9))) }
    }

    private func leg(at p: (Double, Double, Double), length len: Double) -> SCNNode {
        let pivot = SCNNode(); pivot.position = v(p.0, p.1, p.2)
        let capsule = SCNCapsule(capRadius: 5.2, height: CGFloat(len + 10.4)); capsule.materials = [fur]
        let shin = SCNNode(geometry: capsule); shin.position = v(0, -len / 2 - 1, 0)
        pivot.addChildNode(shin)
        pivot.addChildNode(sphere(6, cream, scale: (1, 0.6, 1.25), at: (0, -len - 4, 1.5)))
        rig.addChildNode(pivot)
        return pivot
    }

    private func buildLegs() {
        legFL = leg(at: (-8, 18, 13), length: 10); legFR = leg(at: (8, 18, 13), length: 10)
        legBL = leg(at: (-10, 17, -16), length: 9); legBR = leg(at: (10, 17, -16), length: 9)
    }

    private func buildTail() {
        // Overlapping capsules chained joint to joint, so the tail curls and sways; every other one striped.
        var parent = SCNNode(); parent.position = v(0, 24, -24); rig.addChildNode(parent)
        for i in 0..<7 {
            let joint = SCNNode(); joint.position = v(0, i == 0 ? 0 : 6.5, 0)
            let g = SCNCapsule(capRadius: CGFloat(4.6 - Double(i) * 0.25), height: 13); g.materials = [i % 2 == 1 ? stripe : fur]
            let seg = SCNNode(geometry: g); seg.position = v(0, 3.25, 0)
            joint.addChildNode(seg); parent.addChildNode(joint)
            tailSegments.append(joint); parent = joint
        }
    }

    private func buildHead() {
        head.position = v(0, 50, 8); rig.addChildNode(head)
        head.addChildNode(sphere(25, fur, scale: (1.12, 0.97, 1)))
        head.addChildNode(sphere(9, cream, scale: (1, 0.78, 0.8), at: (-6.5, -8, 19)))
        head.addChildNode(sphere(9, cream, scale: (1, 0.78, 0.8), at: (6.5, -8, 19)))
        head.addChildNode(sphere(2.6, pink, scale: (1.3, 0.9, 1), at: (0, -3, 24.5)))
        for i in -1...1 { head.addChildNode(sphere(2.2, stripe, scale: (0.7, 2.4, 0.7), at: (Double(i) * 5, 18, 15 - Double(abs(i)) * 1.5))) }
        for side in [-1.0, 1.0] {
            let eye = SCNNode(); eye.position = v(side * 10.5, 2, 19.5)
            eye.addChildNode(sphere(6.3, white, scale: (1, 1.1, 0.55)))
            eye.addChildNode(sphere(4.4, iris, scale: (1, 1.1, 0.4), at: (0, 0, 2.6)))
            eye.addChildNode(sphere(2.3, black, scale: (0.8, 1.4, 0.4), at: (0, 0, 4.2)))
            eye.addChildNode(sphere(1.1, white, scale: (1, 1, 0.4), at: (1.4, 1.8, 4.8)))
            head.addChildNode(eye); eyes.append(eye)

            let outer = SCNCone(topRadius: 0, bottomRadius: 9.5, height: 17); outer.materials = [fur]
            let inner = SCNCone(topRadius: 0, bottomRadius: 5.5, height: 11); inner.materials = [pink]
            let ear = SCNNode(geometry: outer); ear.position = v(side * 15, 21, 2); ear.eulerAngles = v(-0.12, 0, -side * 0.38)
            let innerNode = SCNNode(geometry: inner); innerNode.position = v(0, -2, 3.2); ear.addChildNode(innerNode)
            head.addChildNode(ear)
        }
        // Small "w" smile, extruded from a stroked path.
        let smile = CGMutablePath()
        smile.move(to: CGPoint(x: -4, y: 0)); smile.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: -2, y: -2.6))
        smile.addQuadCurve(to: CGPoint(x: 4, y: 0), control: CGPoint(x: 2, y: -2.6))
        let shape = SCNShape(path: NSBezierPath(cgPath: smile.copy(strokingWithWidth: 1.1, lineCap: .round, lineJoin: .round, miterLimit: 2)),
                             extrusionDepth: 0.6)
        shape.materials = [black]
        mouth.geometry = shape; mouth.position = v(0, -8.5, 24); head.addChildNode(mouth)
    }
}
