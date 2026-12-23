import SwiftUI
import AppKit

/// Small floating panel (does not take focus from Chrome).
final class HUDPanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: NSRect(x: 20, y: 300, width: 220, height: 420),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        contentView = content
    }
    override var canBecomeKey: Bool { false }
}

private let bg = Color(red: 0.08, green: 0.086, blue: 0.106)
private let card = Color(red: 0.15, green: 0.165, blue: 0.19)
private let btn = Color(red: 0.2, green: 0.215, blue: 0.243)
private let blue = Color(red: 0.184, green: 0.435, blue: 0.878)
private let amber = Color(red: 1, green: 0.71, blue: 0.28)
private let gold = Color(red: 1, green: 0.83, blue: 0.3)
private let mint = Color(red: 0.37, green: 0.89, blue: 0.76)
private let grey = Color(red: 0.6, green: 0.64, blue: 0.68)

struct Pill: ButtonStyle {
    var fill: Color = btn
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(fill.opacity(configuration.isPressed ? 0.7 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct HUDView: View {
    @ObservedObject var m = Model.shared
    var measure: () -> Void
    var hide: () -> Void

    var windText: String {
        let a = abs(m.wind)
        let n = a == a.rounded() ? String(Int(a)) : String(format: "%.1f", a)
        return m.wind == 0 ? "0" : (m.wind < 0 ? "← \(n)" : "\(n) →")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Boomz แรงยิง").font(.system(size: 13, weight: .bold))
                Spacer()
                status
            }
            // wind
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text("ลม (เลือกเอง)"); Spacer(); Text("⌥← ⌥→") }.font(.system(size: 10)).foregroundColor(grey)
                HStack(spacing: 4) {
                    Button("◀") { m.windLeft() }.buttonStyle(Pill(fill: m.wind < 0 ? Color.orange : btn))
                    Text(windText).font(.system(size: 16, weight: .semibold, design: .monospaced)).foregroundColor(amber).frame(width: 56)
                    Button("▶") { m.windRight() }.buttonStyle(Pill(fill: m.wind > 0 ? Color.orange : btn))
                }
                HStack(spacing: 3) {
                    ForEach(0..<6) { n in
                        Button("\(n)") { m.windMag(Double(n)) }
                            .buttonStyle(Pill(fill: Int(abs(m.wind).rounded(.down)) == n && abs(m.wind) == Double(n) ? blue : btn))
                    }
                }
                HStack(spacing: 3) {
                    Button("−0.1") { m.windFine(-0.1) }.buttonStyle(Pill())
                    Button("+0.1") { m.windFine(0.1) }.buttonStyle(Pill())
                }
            }.padding(7).background(card).clipShape(RoundedRectangle(cornerRadius: 8))

            // angle
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.angleFromGame ? "มุม (อ่านจากเกม)" : (m.angleOverride != nil ? "มุม (ตั้งเอง)" : "มุม (อ่านไม่ได้)"))
                        .font(.system(size: 10)).foregroundColor(grey)
                    Text("\(m.angle)°").font(.system(size: 16, weight: .semibold, design: .monospaced))
                }
                Spacer()
                Button("−") { m.nudgeAngle(-1) }.buttonStyle(Pill()).frame(width: 28)
                Button("+") { m.nudgeAngle(1) }.buttonStyle(Pill()).frame(width: 28)
                if m.angleOverride != nil { Button("A") { m.angleAuto() }.buttonStyle(Pill(fill: blue)).frame(width: 24) }
            }.padding(7).background(card).clipShape(RoundedRectangle(cornerRadius: 8))

            // result
            VStack(alignment: .leading, spacing: 2) {
                if let d = m.dist, let h = m.height {
                    Text(String(format: "ระยะ %.1f ช่อง · สูง %@%.1f", d, h >= 0 ? "+" : "−", abs(h)))
                        .font(.system(size: 10)).foregroundColor(Color(red: 0.85, green: 0.77, blue: 0.54))
                    if let p = m.power, !m.miss {
                        Text("★ \(m.angle)° → \(p)%").font(.system(size: 18, weight: .bold, design: .monospaced)).foregroundColor(gold)
                    } else {
                        Text("มุมนี้ยิงไม่ถึง").font(.system(size: 14, weight: .semibold)).foregroundColor(.red)
                    }
                } else {
                    Text(m.geo == nil ? "ยังไม่เจอไม้บรรทัดใต้เกม" : "กด ⌥R แล้วคลิกตัวเรา → เป้า")
                        .font(.system(size: 12)).foregroundColor(grey)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(7)
             .background(Color(red: 0.23, green: 0.2, blue: 0.125)).clipShape(RoundedRectangle(cornerRadius: 8))

            if !m.table.isEmpty {
                VStack(spacing: 3) {
                    ForEach(m.table) { row in
                        HStack {
                            Text("\(row.a)°").foregroundColor(mint)
                            Spacer()
                            Text(row.p.map { "\($0)%" } ?? "ไม่ถึง").foregroundColor(row.p == nil ? grey : .white)
                        }.font(.system(size: 12, design: .monospaced))
                    }
                }.padding(.horizontal, 7).padding(.vertical, 5).background(card).clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 5) {
                Button("วัด ⌥R") { measure() }.buttonStyle(Pill(fill: blue))
                Button(m.drawLines ? "ซ่อนเส้น" : "โชว์เส้น") { m.drawLines.toggle() }.buttonStyle(Pill())
                Button("ย่อ ⌥H") { hide() }.buttonStyle(Pill())
            }
        }
        .padding(10)
        .frame(width: 220)
        .background(bg.opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12)))
        .foregroundColor(.white)
    }

    @ViewBuilder var status: some View {
        if !m.permission {
            Text("ขอสิทธิ์จอ").font(.system(size: 10)).padding(.horizontal, 6).padding(.vertical, 1)
                .background(Color.red.opacity(0.35)).clipShape(Capsule())
        } else if m.geo != nil {
            Text("เจอเกม").font(.system(size: 10)).foregroundColor(Color(red: 0.62, green: 0.94, blue: 0.72))
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Color(red: 0.12, green: 0.23, blue: 0.16)).clipShape(Capsule())
        } else {
            Text("หาเกม…").font(.system(size: 10)).foregroundColor(grey)
        }
    }
}

/// Folded HUD: a small pill that keeps showing the wind and the power.
struct MiniView: View {
    @ObservedObject var m = Model.shared
    var onTap: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(blue).frame(width: 22, height: 22).overlay(Text("◎").font(.system(size: 12)).foregroundColor(.white))
            Text(m.wind == 0 ? "ลม 0" : String(format: "ลม %@%.1f", m.wind < 0 ? "←" : "→", abs(m.wind)))
                .font(.system(size: 12, design: .monospaced)).foregroundColor(amber)
            if let p = m.power { Text("\(m.angle)° \(p)%").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(gold) }
        }
        .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 4)
        .background(bg.opacity(0.95)).clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture { onTap() }
    }
}
