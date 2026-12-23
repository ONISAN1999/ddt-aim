import AppKit
import Combine

/// Transparent window over the whole screen, above Chrome. Clicks pass through to the game,
/// except while measuring (then the first click = our character, the second = the target).
final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: NSView {
    let model = Model.shared
    private var subs = Set<AnyCancellable>()
    var onDone: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        model.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.needsDisplay = true }
        }.store(in: &subs)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with e: NSEvent) {
        guard model.measuring > 0 else { return }
        model.setPoint(convert(e.locationInWindow, from: nil))
        if model.measuring == 0 { onDone?() }
    }

    override func keyDown(with e: NSEvent) {
        if e.keyCode == 53 { model.measuring = 0; onDone?() }   // Esc
    }

    private func label(_ s: String, at p: NSPoint, color: NSColor, size: CGFloat = 13) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold),
            .foregroundColor: color
        ]
        let str = NSAttributedString(string: s, attributes: attrs)
        let sz = str.size()
        let box = NSRect(x: p.x - sz.width / 2 - 6, y: p.y - sz.height / 2 - 2, width: sz.width + 12, height: sz.height + 4)
        NSColor(calibratedWhite: 0.06, alpha: 0.85).setFill()
        NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
        str.draw(at: NSPoint(x: box.minX + 6, y: box.minY + 2))
    }

    private func ring(_ p: CGPoint, _ c: NSColor, _ r: CGFloat) {
        let b = NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        b.lineWidth = 3.5; NSColor(calibratedWhite: 0, alpha: 0.6).setStroke(); b.stroke()
        b.lineWidth = 2; c.setStroke(); b.stroke()
    }

    override func draw(_ dirty: NSRect) {
        NSColor.clear.setFill(); dirty.fill()
        let yellow = NSColor(calibratedRed: 1, green: 0.83, blue: 0.3, alpha: 1)
        let red = NSColor(calibratedRed: 1, green: 0.42, blue: 0.36, alpha: 1)

        if model.measuring > 0 {
            NSColor(calibratedWhite: 0, alpha: 0.18).setFill(); bounds.fill()
            let msg = model.measuring == 1 ? "คลิก “ตัวเรา” · Esc ยกเลิก" : "คลิก “เป้า” · Esc ยกเลิก"
            label(msg, at: NSPoint(x: bounds.midX, y: 80), color: .white, size: 18)
            if let s = model.selfPt, model.measuring == 2 { ring(s, .systemBlue, 16) }
            return
        }
        guard model.visible else { return }
        if let g = model.geo {
            // faint outline of the game area so you can see the ruler was found
            let r = NSRect(x: g.left, y: g.top, width: g.width, height: g.bottom - g.top)
            let b = NSBezierPath(rect: r); b.lineWidth = 1
            NSColor(calibratedRed: 0.37, green: 0.89, blue: 0.76, alpha: 0.35).setStroke(); b.stroke()
        }
        guard model.drawLines else { return }
        if let s = model.selfPt { ring(s, .systemBlue, 14) }
        if let t = model.targetPt { ring(t, yellow, 18) }

        if model.path.count > 1 {
            let p = NSBezierPath()
            p.move(to: model.path[0])
            for q in model.path.dropFirst() { p.line(to: q) }
            p.lineWidth = 2
            p.setLineDash([8, 7], count: 2, phase: 0)
            (model.miss ? red : yellow).setStroke(); p.stroke()
            if let top = model.path.min(by: { $0.y < $1.y }), let pw = model.power {
                label("\(model.angle)° \(pw)%", at: NSPoint(x: top.x, y: top.y - 16), color: model.miss ? red : yellow)
            }
        }
        // tick on the game's power bar
        if let g = model.geo, let pw = model.power {
            let x = g.powerX(Double(pw))
            let tw = CGFloat(UserDefaults.standard.object(forKey: "tickW") as? Double ?? 1.0)
            let ln = NSBezierPath()
            ln.move(to: NSPoint(x: x, y: g.barTop - 8)); ln.line(to: NSPoint(x: x, y: g.barBottom + 8))
            ln.lineWidth = tw + 1.2; NSColor(calibratedWhite: 0, alpha: 0.8).setStroke(); ln.stroke()
            ln.lineWidth = tw; yellow.setStroke(); ln.stroke()
            label("\(pw)", at: NSPoint(x: x, y: g.barTop - 20), color: yellow, size: 11)
        }
    }
}
