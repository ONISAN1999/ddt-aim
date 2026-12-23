import Foundation
import CoreGraphics

/// Shot physics, same as the DDT แรงยิง Android app (checked against the Boomz power tables).
/// Units: 1 ช่อง = 100 units, 10 ช่อง = the game view width. x to the right, y up.
enum Physics {
    @inline(__always) static func R(_ v: Double) -> Double {
        let t = (v + 0.005) * 100
        return (t < 0 ? t.rounded(.up) : t.rounded(.down)) / 100
    }

    struct Sim {
        var best: Double
        var bestIndex: Int
        var pts: [CGPoint]
    }

    /// F = power*20, a = angle in degrees, dir = +1 right / -1 left, w = wind (+ right).
    /// tx, ty = target relative to the shooter in units (ty up positive).
    static func sim(_ F: Double, _ a: Double, _ dir: Int, _ w: Double, _ tx: Double, _ ty: Double, keep: Bool) -> Sim {
        let g = dir > 0 ? -a : a - 180
        let r = g / 180 * Double.pi
        var vx = F * cos(r), vy = F * sin(r)
        var x = 30.0 * Double(dir), y = 20.0
        var px = x, py = y
        let wf = w * 240
        var pts: [CGPoint] = keep ? [CGPoint(x: x, y: y)] : []
        var best = 1e9, bi = 0
        for i in 1..<1500 {
            let ax = R((wf - 2 * vx) / 10); vx = R(vx + ax * 0.04); x = R(x + R(vx * 0.04))
            let ay = R((7000 - 2 * vy) / 10); vy = R(vy + ay * 0.04); y = R(y - R(vy * 0.04))
            if keep { pts.append(CGPoint(x: x, y: y)) }
            let dx = x - px, dy = y - py, L = dx * dx + dy * dy
            var t = L > 0 ? ((tx - px) * dx + (ty - py) * dy) / L : 0
            t = max(0, min(1, t))
            let d = hypot(px + t * dx - tx, py + t * dy - ty)
            if d < best { best = d; bi = i }
            px = x; py = y
            if (vy > 0 && y < ty - 800) || y < -3000 || abs(x) > 8000 { break }
        }
        return Sim(best: best, bestIndex: bi, pts: pts)
    }

    struct Solve { var power: Int; var err: Double }

    static func solve(_ a: Double, _ dir: Int, _ w: Double, _ tx: Double, _ ty: Double) -> Solve {
        var bp = 0, bb = 1e9
        for p in 0...100 {
            let s = sim(Double(p) * 20, a, dir, w, tx, ty, keep: false)
            if s.best < bb { bb = s.best; bp = p }
        }
        return Solve(power: bp, err: bb)
    }
}
