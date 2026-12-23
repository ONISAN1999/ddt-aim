import AppKit
import Combine

/// Everything the HUD shows and the overlay draws. Points are screen points, top-left origin.
final class Model: ObservableObject {
    static let shared = Model()

    // input
    @Published var wind: Double = 0 { didSet { recompute() } }
    @Published var angleRead: Int? = nil { didSet { if angleRead != oldValue { recompute() } } }
    @Published var angleOverride: Int? = nil { didSet { recompute() } }
    @Published var geo: GameGeo? = nil { didSet { if geo != oldValue { recompute() } } }
    @Published var selfPt: CGPoint? = nil
    @Published var targetPt: CGPoint? = nil

    // state
    @Published var permission = ScreenReader.hasPermission
    @Published var measuring = 0          // 0 off, 1 pick self, 2 pick target
    @Published var visible = true
    @Published var drawLines = true

    // output
    @Published var dist: Double? = nil     // ช่อง
    @Published var height: Double? = nil   // ช่อง, + = target higher
    @Published var power: Int? = nil
    @Published var miss = false
    struct Row: Identifiable { var a: Int; var p: Int?; var id: Int { a } }
    @Published var table: [Row] = []
    @Published var path: [CGPoint] = []

    var angle: Int { angleOverride ?? angleRead ?? 45 }
    var angleFromGame: Bool { angleOverride == nil && angleRead != nil }

    // MARK: wind (same buttons as the mockup)
    func windLeft() { setWind(wind > 0 ? -wind : wind - 1) }
    func windRight() { setWind(wind < 0 ? -wind : wind + 1) }
    func windMag(_ n: Double) { setWind(n == 0 ? 0 : (wind < 0 ? -n : n)) }
    func windFine(_ d: Double) {
        let m = max(0, abs(wind) + d)
        setWind(wind < 0 ? -m : m)
    }
    func setWind(_ v: Double) { wind = max(-5, min(5, (v * 10).rounded() / 10)) }

    func nudgeAngle(_ d: Int) { angleOverride = max(0, min(90, angle + d)) }
    func angleAuto() { angleOverride = nil }

    // MARK: measuring
    func setPoint(_ p: CGPoint) {
        if measuring == 1 { selfPt = p; measuring = 2 }
        else if measuring == 2 { targetPt = p; measuring = 0; recompute() }
    }

    func recompute() {
        guard let g = geo, let s = selfPt, let t = targetPt else {
            dist = nil; height = nil; power = nil; table = []; path = []; return
        }
        let k = 100 / g.S                                // units per point
        let dx = Double((t.x - s.x) * k), dy = Double((s.y - t.y) * k)
        let dir = dx >= 0 ? 1 : -1
        dist = abs(dx) / 100
        height = dy / 100
        let r = Physics.solve(Double(angle), dir, wind, dx, dy)
        power = r.power
        miss = r.err > 40
        table = [20, 30, 50, 65].map { a in
            let q = Physics.solve(Double(a), dir, wind, dx, dy)
            return Row(a: a, p: q.err > 40 ? nil : q.power)
        }
        let sim = Physics.sim(Double(r.power) * 20, Double(angle), dir, wind, dx, dy, keep: true)
        let end = min(sim.bestIndex + 1, sim.pts.count)
        path = sim.pts.prefix(end).map { CGPoint(x: s.x + $0.x / k, y: s.y - $0.y / k) }
    }
}
