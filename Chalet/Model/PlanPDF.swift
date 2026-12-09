import UIKit

/// A printable floor plan: both floors to scale with every piece, its size, outlets, the front-door swing,
/// plus a second page listing every piece, the shopping list and the fit check.
enum PlanPDF {
    static func make(_ l: Layout, rules: Rules, fit: FitReport) -> URL? {
        let page = CGRect(x: 0, y: 0, width: 792, height: 612)   // US Letter, landscape
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(l.name) - floor plan.pdf")
        let r = UIGraphicsPDFRenderer(bounds: page)
        do {
            try r.writePDF(to: url) { ctx in
                ctx.beginPage()
                UIColor.white.setFill(); ctx.fill(page)
                drawPlans(l, rules: rules, in: page)
                ctx.beginPage()
                UIColor.white.setFill(); ctx.fill(page)
                drawList(l, rules: rules, fit: fit, in: page)
                // move-in day: the carrying order with a box to tick and where each piece goes off the walls
                let steps = MoveIn.order(l, rules: rules, report: fit)
                var from = 0
                while from < steps.count {
                    ctx.beginPage()
                    UIColor.white.setFill(); ctx.fill(page)
                    from = drawMoveIn(l, steps, from: from, rules: rules, in: page)
                }
            }
            return url
        } catch {
            return nil
        }
    }

    private static func text(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight = .regular, _ color: UIColor = .black) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    }

    private static func drawCentered(_ a: NSAttributedString, at p: CGPoint) {
        let s = a.size()
        a.draw(at: CGPoint(x: p.x - s.width / 2, y: p.y - s.height / 2))
    }

    private static let palette: [String: UIColor] = [
        "plant": UIColor(red: 0.55, green: 0.75, blue: 0.5, alpha: 0.85),
        "rug": UIColor(red: 0.85, green: 0.8, blue: 0.7, alpha: 0.5),
        "wall": UIColor(red: 0.7, green: 0.75, blue: 0.85, alpha: 0.8)
    ]

    private static func drawPlans(_ l: Layout, rules: Rules, in page: CGRect) {
        text("The Chalet: \(l.name)", 18, .bold).draw(at: CGPoint(x: 36, y: 22))
        let df = DateFormatter(); df.dateStyle = .medium
        text("Measured in feet and inches. Front wall at the bottom. Printed \(df.string(from: Date())).", 9, .regular, .darkGray).draw(at: CGPoint(x: 36, y: 46))
        let s: CGFloat = 1.5  // points per inch
        drawFloor(.main, l, rules, origin: CGPoint(x: 56, y: 100), s: s, title: "Main floor")
        drawFloor(.loft, l, rules, origin: CGPoint(x: 56 + 210 * s + 60, y: 100), s: s, title: "Loft")
        // scale bar
        let y: CGFloat = 588, x0: CGFloat = 52
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.setStrokeColor(UIColor.black.cgColor); ctx.setLineWidth(1.2)
        ctx.move(to: CGPoint(x: x0, y: y)); ctx.addLine(to: CGPoint(x: x0 + 60 * s, y: y)); ctx.strokePath()
        for i in 0...5 { ctx.move(to: CGPoint(x: x0 + CGFloat(i) * 12 * s, y: y - 3)); ctx.addLine(to: CGPoint(x: x0 + CGFloat(i) * 12 * s, y: y + 3)); ctx.strokePath() }
        text("5 feet", 8).draw(at: CGPoint(x: x0 + 60 * s + 6, y: y - 6))
    }

    private static func drawFloor(_ f: Floor, _ l: Layout, _ rules: Rules, origin o: CGPoint, s: CGFloat, title: String) {
        let ctx = UIGraphicsGetCurrentContext()!
        func P(_ x: Double, _ z: Double) -> CGPoint { CGPoint(x: o.x + CGFloat(x) * s, y: o.y + CGFloat(z) * s) }
        func R(_ r: Rect) -> CGRect { CGRect(origin: P(r.x0, r.z0), size: CGSize(width: CGFloat(r.w) * s, height: CGFloat(r.d) * s)) }
        let B = Plan.bound(f)
        text(title, 12, .semibold).draw(at: CGPoint(x: o.x, y: o.y - 34))
        // fixed parts of the unit
        for fx in Plan.fixed(f) where fx.rect.overlaps(B, tol: 0) {
            let rr = R(fx.rect).intersection(R(B))
            ctx.setFillColor(UIColor(white: 0.86, alpha: 1).cgColor); ctx.fill(rr)
            if rr.width > 40 && rr.height > 14, fx.name != "the baseboard heater" {
                drawCentered(text(fx.name.replacingOccurrences(of: "the ", with: ""), 6.5, .regular, .darkGray), at: CGPoint(x: rr.midX, y: rr.midY))
            }
        }
        // front door swing
        if f == .main {
            let h = P(Places.doorHinge.x, Places.doorHinge.y), rad = CGFloat(Places.doorLeaf) * s
            ctx.setStrokeColor(UIColor.gray.cgColor); ctx.setLineWidth(0.7); ctx.setLineDash(phase: 0, lengths: [3, 2])
            let arc = (0...16).map { i -> CGPoint in
                let ang = Double(i) / 16 * .pi / 2
                return CGPoint(x: h.x - rad * CGFloat(cos(ang)), y: h.y - rad * CGFloat(sin(ang)))
            }
            ctx.beginPath(); ctx.addLines(between: arc); ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            ctx.move(to: h); ctx.addLine(to: CGPoint(x: h.x, y: h.y - rad)); ctx.strokePath()
            drawCentered(text("door", 6, .regular, .gray), at: CGPoint(x: h.x - rad * 0.55, y: h.y - rad * 0.3))
        }
        // pieces (rugs first)
        let pieces = l.pieces.filter { $0.floor == f }.sorted { ($0.kind == "rug" ? 0 : 1) < ($1.kind == "rug" ? 0 : 1) }
        var labels: [() -> Void] = []
        for p in pieces {
            guard let inf = rules.info(p) else { continue }
            let a = p.rot * .pi / 180, c = cos(a), sn = sin(a)
            let fill = palette[p.kind] ?? (p.status == .toBuy ? UIColor(red: 1, green: 0.86, blue: 0.7, alpha: 0.9) : UIColor(red: 0.93, green: 0.9, blue: 0.84, alpha: 0.95))
            for fr in inf.fp {
                let corners = [(fr.x0, fr.z0), (fr.x1, fr.z0), (fr.x1, fr.z1), (fr.x0, fr.z1)].map { q -> CGPoint in
                    let x = q.0 * p.sx, z = q.1 * p.sz
                    return P(p.x + x * c - z * sn, p.z + x * sn + z * c)
                }
                ctx.beginPath(); ctx.addLines(between: corners); ctx.closePath()
                ctx.setFillColor(fill.cgColor); ctx.setStrokeColor(UIColor(white: 0.25, alpha: 1).cgColor); ctx.setLineWidth(0.8)
                ctx.drawPath(using: .fillStroke)
            }
            let hull = rules.hull(p), size = rules.size(p)
            let center = P(hull.cx, hull.cz)
            if p.kind != "plant" { labels.append {
                let name = text(p.name, 6.2, .semibold), dims = text("\(feetInches(size.w)) × \(feetInches(size.d))", 5.6, .regular, .darkGray)
                let wPts = CGFloat(hull.w) * s, dPts = CGFloat(hull.d) * s
                let need = max(name.size().width, dims.size().width) + 4
                if need <= wPts && dPts >= 18 {
                    drawCentered(name, at: CGPoint(x: center.x, y: center.y - 4))
                    drawCentered(dims, at: CGPoint(x: center.x, y: center.y + 4))
                } else if need <= dPts && wPts >= 18 {
                    // tall, narrow pieces: label along their length
                    ctx.saveGState(); ctx.translateBy(x: center.x, y: center.y); ctx.rotate(by: -.pi / 2)
                    drawCentered(name, at: CGPoint(x: 0, y: -4)); drawCentered(dims, at: CGPoint(x: 0, y: 4))
                    ctx.restoreGState()
                } else if dims.size().width + 2 <= wPts {
                    drawCentered(dims, at: center)
                }
            } }
        }
        labels.forEach { $0() }
        // outlets
        for ol in l.outlets where ol.floor == f {
            let pt = P(ol.x, ol.z)
            let col: UIColor = ol.kind.powered ? .systemOrange : (ol.kind == .sw ? .gray : .systemBlue)
            ctx.setFillColor(col.cgColor); ctx.fillEllipse(in: CGRect(x: pt.x - 2.6, y: pt.y - 2.6, width: 5.2, height: 5.2))
        }
        // walls and overall dimensions
        ctx.setStrokeColor(UIColor.black.cgColor); ctx.setLineWidth(2.4); ctx.stroke(R(B))
        ctx.setLineWidth(0.6)
        let top = o.y - 10
        ctx.move(to: CGPoint(x: o.x, y: top)); ctx.addLine(to: CGPoint(x: o.x + CGFloat(B.w) * s, y: top)); ctx.strokePath()
        drawCentered(text(feetInches(B.w), 7.5, .medium), at: CGPoint(x: o.x + CGFloat(B.w) * s / 2, y: top - 6))
        let left = o.x - 10
        ctx.move(to: CGPoint(x: left, y: o.y)); ctx.addLine(to: CGPoint(x: left, y: o.y + CGFloat(B.d) * s)); ctx.strokePath()
        let dim = text(feetInches(B.d), 7.5, .medium)
        ctx.saveGState(); ctx.translateBy(x: left - 7, y: o.y + CGFloat(B.d) * s / 2); ctx.rotate(by: -.pi / 2)
        drawCentered(dim, at: .zero); ctx.restoreGState()
    }

    /// One page of the move-in list, starting at step `from`. Returns the index of the first step that didn't fit.
    private static func drawMoveIn(_ l: Layout, _ steps: [MoveIn.Step], from: Int, rules: Rules, in page: CGRect) -> Int {
        let ctx = UIGraphicsGetCurrentContext()!
        text(from == 0 ? "Move-in day" : "Move-in day (continued)", 16, .bold).draw(at: CGPoint(x: 36, y: 24))
        var y: CGFloat = 50
        if from == 0 {
            text("Carry things in from the top down: the loft first, then the main floor from the far corner back to the door. \"Where it goes\" is measured with a tape from the walls to the nearest edge of the piece.", 8.5, .regular, .darkGray)
                .draw(in: CGRect(x: 36, y: y, width: 720, height: 24))
            y += 22
            let door = l.doorWidth, stairs = l.stairWidth
            text("Front door opening: \(feetInches(door ?? Places.defaultDoor))\(door == nil ? " (estimate, measure it)" : "")     Stairs: \(feetInches(stairs ?? Places.defaultStairs))\(stairs == nil ? " (estimate, measure them)" : "")", 8.5, .semibold)
                .draw(at: CGPoint(x: 36, y: y))
            y += 20
        }
        let cols: [CGFloat] = [36, 56, 250, 372, 446]
        for (i, h) in ["", "Piece", "Size (W × D × H)", "Room", "Where it goes"].enumerated() { text(h, 8, .semibold, .darkGray).draw(at: CGPoint(x: cols[i], y: y)) }
        y += 14
        var i = from
        while i < steps.count {
            if y > 586 { break }
            let s = steps[i], p = s.piece, size = rules.size(p)
            // a section line where the loft ends and the main floor begins
            if i == from || steps[i - 1].piece.floor != p.floor {
                if y > 566 { break }
                text(p.floor == .loft ? "Up to the loft" : "Main floor", 9.5, .bold).draw(at: CGPoint(x: 36, y: y + 2))
                y += 17
            }
            ctx.setStrokeColor(UIColor.black.cgColor); ctx.setLineWidth(0.8)
            ctx.stroke(CGRect(x: 37, y: y + 0.5, width: 9, height: 9))
            if p.placed == true {
                ctx.move(to: CGPoint(x: 39, y: y + 5)); ctx.addLine(to: CGPoint(x: 41, y: y + 7.5)); ctx.addLine(to: CGPoint(x: 44.5, y: y + 2.5)); ctx.strokePath()
            }
            var name = "\(i + 1). \(p.name)"
            if let e = s.entry { name += e.level == .problem ? "  (may not fit in)" : "  (tight fit)" }
            text(name, 8.5, .semibold, s.entry?.level == .problem ? .systemRed : .black).draw(in: CGRect(x: cols[1], y: y, width: cols[2] - cols[1] - 6, height: 11))
            text("\(feetInches(size.w)) × \(feetInches(size.d)) × \(feetInches(size.h))", 8.5).draw(at: CGPoint(x: cols[2], y: y))
            text(rules.room(p).capitalized, 8.5).draw(at: CGPoint(x: cols[3], y: y))
            text(MoveIn.tapeText(s.tape), 8.5).draw(in: CGRect(x: cols[4], y: y, width: page.width - cols[4] - 30, height: 11))
            y += 14
            i += 1
        }
        return max(i, from + 1)
    }

    private static func drawList(_ l: Layout, rules: Rules, fit: FitReport, in page: CGRect) {
        text("Every piece", 16, .bold).draw(at: CGPoint(x: 36, y: 24))
        var y: CGFloat = 52
        let cols: [CGFloat] = [36, 250, 320, 470, 540, 610]
        for (i, h) in ["Piece", "Floor", "Size (W × D × H)", "Status", "Price", "Store"].enumerated() { text(h, 8, .semibold, .darkGray).draw(at: CGPoint(x: cols[i], y: y)) }
        y += 14
        var total = 0.0
        for p in l.pieces.sorted(by: { ($0.floor.rawValue, $0.name) < ($1.floor.rawValue, $1.name) }) {
            if y > 420 { break }
            let s = rules.size(p)
            let row = [p.name, p.floor.label, "\(feetInches(s.w)) × \(feetInches(s.d)) × \(feetInches(s.h))", p.status.label, p.price.map { money($0) } ?? "", p.store ?? ""]
            for (i, v) in row.enumerated() { text(v, 8).draw(at: CGPoint(x: cols[i], y: y)) }
            if p.status == .toBuy { total += p.price ?? 0 }
            y += 12
        }
        y += 6
        text("Still to buy: \(money(total))\(l.budget.map { " of a \(money($0)) budget" } ?? "")", 9, .semibold).draw(at: CGPoint(x: 36, y: y))
        y += 26
        text("Fit check", 14, .bold).draw(at: CGPoint(x: 36, y: y)); y += 20
        let found = fit.issues.filter { $0.level != .note }
        if found.isEmpty { text("Nothing blocks a door, the stairs or a heater, and every walkway is wide enough.", 8.5).draw(at: CGPoint(x: 36, y: y)); y += 12 }
        for iss in found.prefix(12) {
            text((iss.level == .problem ? "✕ " : "! ") + iss.title, 8.5, .semibold, iss.level == .problem ? .systemRed : .systemOrange).draw(at: CGPoint(x: 36, y: y))
            y += 11
        }
        y += 8
        for r in fit.routes {
            if y > 590 { break }
            text("\(r.route.name): \(r.width >= 59 ? "5′ or more" : feetInches(r.width)) wide", 8).draw(at: CGPoint(x: 36, y: y))
            y += 11
        }
    }
}
