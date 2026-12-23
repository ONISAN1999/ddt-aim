import AppKit
import CoreGraphics
import ScreenCaptureKit
import Vision

/// Where the game sits on screen, found from the ruler (1–10) the Boomz web page draws under the game.
/// All values in screen points, top-left origin of the screen the overlay covers.
struct GameGeo: Equatable {
    var left: CGFloat      // x of ruler 0 = game left edge
    var rulerY: CGFloat    // y of the ruler's major-tick row
    var S: CGFloat         // points per ช่อง (10 ช่อง = game width)

    var width: CGFloat { S * 10 }
    var top: CGFloat { rulerY - 0.22 * S - 6 * S }
    var bottom: CGFloat { rulerY - 0.22 * S }
    /// x of power p% on the game's power bar
    func powerX(_ p: Double) -> CGFloat { left + (1.466 + CGFloat(p) / 100 * 4.984) * S }
    var barTop: CGFloat { rulerY - 0.56 * S }
    var barBottom: CGFloat { rulerY - 0.30 * S }
    /// box around the angle number in the gauge (bottom-left of the game)
    var gaugeText: CGRect { CGRect(x: left + 0.05 * S, y: rulerY - 0.85 * S, width: 0.8 * S, height: 0.52 * S) }
}

/// Pixel buffer of one screenshot (RGBA8).
final class Frame {
    let w: Int, h: Int
    let px: [UInt8]
    let cg: CGImage
    init?(_ img: CGImage) {
        let w = img.width, h = img.height
        self.w = w; self.h = h; cg = img
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        if !ok { return nil }
        px = buf
    }
    @inline(__always) func lum(_ x: Int, _ y: Int) -> Int {
        let i = (y * w + x) * 4
        return (Int(px[i]) * 3 + Int(px[i + 1]) * 6 + Int(px[i + 2])) / 10
    }
}

enum Ruler {
    /// Centres of thin dark marks with light on both sides along row y.
    static func ticks(_ f: Frame, _ y: Int, _ sc: Double) -> [Double]? {
        var xs: [Double] = []
        var x = 4
        let maxRun = Int(6 * sc)
        while x < f.w - 4 {
            if f.lum(x, y) < 75 {
                let s = x
                while x < f.w - 4 && f.lum(x, y) < 75 { x += 1 }
                if x - s <= maxRun && f.lum(s - 3, y) > 130 && f.lum(min(f.w - 1, x + 2), y) > 130 {
                    xs.append(Double(s + x - 1) / 2)
                    if xs.count > 120 { return nil }
                }
            } else { x += 1 }
        }
        return xs
    }

    static func near(_ xs: [Double], _ t: Double, _ tol: Double) -> Bool {
        var lo = 0, hi = xs.count
        while lo < hi { let m = (lo + hi) / 2; if xs[m] < t - tol { lo = m + 1 } else { hi = m } }
        return lo < xs.count && abs(xs[lo] - t) <= tol
    }

    struct Chain { var count = 0; var step = 0.0; var start = 0.0; var last = 0.0 }

    /// Longest run of evenly spaced marks with a step in [smin, smax].
    static func chain(_ xs: [Double], _ smin: Double, _ smax: Double) -> Chain {
        var best = Chain()
        let n = xs.count
        for i in 0..<n {
            var j = i + 1
            while j < min(n, i + 8) {
                let s = xs[j] - xs[i]
                j += 1
                if s < smin || s > smax { continue }
                var cnt = 2, last = xs[j - 1]
                let tol = max(2, 0.03 * s)
                while true {
                    let t = last + s
                    var lo = 0, hi = n
                    while lo < hi { let m = (lo + hi) / 2; if xs[m] < t - tol { lo = m + 1 } else { hi = m } }
                    if lo < n && abs(xs[lo] - t) <= tol { last = xs[lo]; cnt += 1 } else { break }
                }
                if cnt > best.count { best = Chain(count: cnt, step: s, start: xs[i], last: last) }
            }
        }
        return best
    }

    /// Finds the ruler: a row with 8–11 big ticks (1…9) and, a few px away, a row with the half ticks too.
    /// Returns (left, rowY, S) in pixels.
    static func find(_ f: Frame) -> (Double, Double, Double)? {
        let sc = max(1.0, Double(f.w) / 1800)
        var rows: [Int: [Double]] = [:]
        for y in Int(Double(f.h) * 0.5)..<(f.h - 2) {
            if let xs = ticks(f, y, sc), xs.count >= 8 { rows[y] = xs }
        }
        let W = Double(f.w)
        let span = Int(20 * sc)
        var best: (Int, Int, Chain)? = nil
        for (y, xs) in rows {
            let c = chain(xs, W * 0.04, W * 0.12)
            if c.count < 8 || c.count > 11 { continue }
            let tol = max(2, 0.04 * c.step)
            var mids = 0
            for k in 0..<(c.count - 1) where near(xs, c.start + c.step * (Double(k) + 0.5), tol) { mids += 1 }
            if mids > 1 { continue }             // this row has the half ticks too: not the big-ticks-only row
            var partner = false
            for dy in -span...span {
                guard let h = rows[y + dy] else { continue }
                let ch = chain(h, c.step * 0.45, c.step * 0.55)
                if ch.count >= 15 && abs(ch.step * 2 - c.step) < 0.05 * c.step { partner = true; break }
            }
            if !partner { continue }
            if best == nil || c.count > best!.1 || (c.count == best!.1 && y > best!.0) { best = (y, c.count, c) }
        }
        guard let (y, _, c) = best else { return nil }
        let S = (c.last - c.start) / Double(c.count - 1)
        var around: [Double] = []
        for dy in -span...span { if let r = rows[y + dy] { around += r } }
        around.sort()
        let left = near(around, c.start - S / 2, max(2, 0.04 * S)) ? c.start - S : c.start
        if left < 0 || left + 10 * S > W * 1.02 { return nil }
        return (left, Double(y), S)
    }
}

enum AngleOCR {
    /// Reads the angle number in the gauge. rect in pixels.
    static func read(_ img: CGImage, _ rect: CGRect) -> Int? {
        let r = rect.integral.intersection(CGRect(x: 0, y: 0, width: img.width, height: img.height))
        guard r.width > 8, r.height > 8, let crop = img.cropping(to: r) else { return nil }
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        req.minimumTextHeight = 0.2
        let h = VNImageRequestHandler(cgImage: crop, options: [:])
        do { try h.perform([req]) } catch { return nil }
        var found: (Int, CGFloat)? = nil
        for o in req.results ?? [] {
            guard let s = o.topCandidates(1).first?.string else { continue }
            let digits = s.filter { $0.isNumber }
            guard !digits.isEmpty, digits.count <= 2, let v = Int(digits), v <= 90 else { continue }
            let area = o.boundingBox.width * o.boundingBox.height
            if found == nil || area > found!.1 { found = (v, area) }
        }
        return found?.0
    }
}

/// Grabs the screen (without this app's windows) and finds the ruler and the angle.
final class ScreenReader {
    struct Result { var geo: GameGeo?; var angle: Int? }

    private var lastGeoPx: (Double, Double, Double)?

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }
    static func askPermission() { _ = CGRequestScreenCaptureAccess() }

    func read(screen: NSScreen) async -> Result? {
        guard ScreenReader.hasPermission else { return nil }
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        let id = CGDirectDisplayID(num.uint32Value)
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let disp = content.displays.first(where: { $0.displayID == id }) else { return nil }
            let me = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
            let filter = SCContentFilter(display: disp, excludingApplications: me, exceptingWindows: [])
            let cfg = SCStreamConfiguration()
            let scale = screen.backingScaleFactor
            cfg.width = Int(CGFloat(disp.width) * scale)
            cfg.height = Int(CGFloat(disp.height) * scale)
            cfg.showsCursor = false
            let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            return analyse(img, pointsWide: CGFloat(disp.width))
        } catch {
            return nil
        }
    }

    func analyse(_ img: CGImage, pointsWide: CGFloat) -> Result {
        guard let f = Frame(img) else { return Result() }
        let k = CGFloat(img.width) / pointsWide            // pixels per point
        var g: (Double, Double, Double)? = nil
        // quick re-check of the last ruler before a full search
        if let last = lastGeoPx {
            let sc = max(1.0, Double(f.w) / 1800)
            for dy in -2...2 {
                let y = Int(last.1) + dy
                guard y > 0, y < f.h, let xs = Ruler.ticks(f, y, sc) else { continue }
                let c = Ruler.chain(xs, last.2 * 0.97, last.2 * 1.03)
                if c.count >= 8, abs(c.start - (last.0 + last.2)) < 4 || abs(c.start - last.0) < 4 { g = last; break }
            }
        }
        if g == nil { g = Ruler.find(f) }
        lastGeoPx = g
        guard let (l, y, S) = g else { return Result() }
        let geo = GameGeo(left: CGFloat(l) / k, rulerY: CGFloat(y) / k, S: CGFloat(S) / k)
        let gr = geo.gaugeText
        let px = CGRect(x: gr.minX * k, y: gr.minY * k, width: gr.width * k, height: gr.height * k)
        return Result(geo: geo, angle: AngleOCR.read(img, px))
    }
}
