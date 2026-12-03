import UIKit

/// A single native, multitouch surface with full-cell hit targets. Visual gutters
/// never create dead zones. No gesture recognizer delays ordinary key touches.
final class KeyboardCanvas: UIView {
    var page: KeyboardPage = .alphabet { didSet { rebuildAccessibility(); setNeedsDisplay() } }
    var shifted = false { didSet { rebuildAccessibility(); setNeedsDisplay() } }
    var capsLocked = false
    var returnLabel = "↵"
    var theme: KeyboardTheme = .reference {
        didSet {
            isOpaque = theme == .reference
            backgroundColor = theme == .reference ? background : .clear
            accessibilityLabel = "Keyboard · " + theme.title
            setNeedsDisplay()
        }
    }
    var popups = true
    var swipeEnabled = true
    var onKey: ((String) -> Void)?
    var onSwipe: (([StrokePoint]) -> Void)?
    var onCursor: ((Int) -> Void)?
    private struct Finger {
        var ticket: Int
        var key: String
        var points: [CGPoint]
        var canSwipe: Bool
        var repeated = false
        var cursorSteps = 0
        var started = Date()
    }
    private enum Input { case key(String), swipe([StrokePoint]) }
    private var fingers: [ObjectIdentifier: Finger] = [:]
    private var order = OrderedInput<Input>()
    private var repeatTimer: Timer?
    private let background = UIColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 1)
    private let normal = UIColor(red: 0.23, green: 0.25, blue: 0.29, alpha: 1)
    private let special = UIColor(red: 0.28, green: 0.29, blue: 0.36, alpha: 1)
    private var ink: UIColor { theme == .glass ? .label : AndroidStyle.ink }
    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true; isOpaque = true
        backgroundColor = background
        accessibilityIdentifier = "keyboardCanvas"
        rebuildAccessibility()
        NotificationCenter.default.addObserver(self,selector:#selector(appearanceChanged),name:UIAccessibility.reduceTransparencyStatusDidChangeNotification,object:nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { repeatTimer?.invalidate(); NotificationCenter.default.removeObserver(self) }
    @objc private func appearanceChanged() { setNeedsDisplay() }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection); setNeedsDisplay()
    }
    private var specs: [KeySpec] { ReferenceLayout.keys(page) }
    private func cell(_ k: KeySpec) -> CGRect {
        CGRect(x: k.x * bounds.width, y: k.y * bounds.height, width: k.width * bounds.width, height: k.height * bounds.height)
    }
    private func visualRect(_ key: KeySpec) -> CGRect {
        let c = cell(key), w = bounds.width, h = bounds.height
        let dx = w * 0.005
        if page == .symbols || page == .more {
            // Rectified photograph: 0, 150, 300, 450 row starts / 560;
            // 110/560 visible height. The large row gaps are intentional.
            return CGRect(x:c.minX+dx,y:CGFloat(Int((key.y * 4).rounded())) * h * 150/560,
                          width:c.width-2*dx,height:h*110/560)
        }
        if page == .numeric {
            return c.insetBy(dx:dx,dy:h*0.009)
        }
        if page == .alphabet {
            let row = min(4, Int((key.y * 5).rounded()))
            let tops: [CGFloat] = [0,107,218,332,447]
            let heights: [CGFloat] = [90,94,94,95,103]
            return CGRect(x:c.minX+dx,y:tops[row]/560*h,width:c.width-2*dx,height:heights[row]/560*h)
        }
        return c.insetBy(dx:dx,dy:h*0.015)
    }
    private func key(at p: CGPoint) -> KeySpec? {
        guard bounds.insetBy(dx: -12, dy: -12).contains(p) else { return nil }
        return specs.first { cell($0).contains(p) } ?? specs.min { hypot(cell($0).midX - p.x, cell($0).midY - p.y) < hypot(cell($1).midX - p.x, cell($1).midY - p.y) }
    }
    func label(_ value: String) -> String {
        switch value {
        case "delete": return "⌫"
        case "shift": return capsLocked ? "⇪" : "⇧"
        case "space": return page == .numeric ? "␣" : ""
        case "emoji": return "☻"
        case "numeric": return "₁₂\n₃₄"
        case "return": return returnLabel == "search" ? "Search" : returnLabel
        default: return shifted && value.count == 1 && value.first!.isLetter ? value.uppercased() : value
        }
    }
    override func draw(_ rect: CGRect) {
        if theme == .reference { background.setFill(); UIRectFill(bounds) }
        else { UIGraphicsGetCurrentContext()?.clear(bounds) }
        let active = Set(fingers.values.map(\.key))
        if page == .numeric {
            let r = CGRect(x: bounds.width*0.005, y: bounds.height*0.009, width: bounds.width*0.13, height: bounds.height*(0.825-0.018))
            if theme == .glass { drawGlassKey(r, special: true, active: false, radius: 12) }
            else { special.setFill(); UIBezierPath(roundedRect:r,cornerRadius:7).fill() }
            ink.withAlphaComponent(0.6).setStroke()
            let line = UIBezierPath(); line.move(to: CGPoint(x: bounds.width * 0.14 - 7, y: 12)); line.addLine(to: CGPoint(x: bounds.width * 0.14 - 7, y: bounds.height * 0.50)); line.lineWidth = 1; line.stroke()
        }
        for k in specs {
            let r = visualRect(k)
            let isSpecial = (k.value.count > 1 && !["space", "numeric", "emoji"].contains(k.value)) || ["+", "-", "*", "/", "%"].contains(k.value) && page == .numeric
            (active.contains(k.value) ? UIColor(red: 0.42, green: 0.47, blue: 0.58, alpha: 1) : isSpecial ? special : normal).setFill()
            let round = ["?123", "ABC", "return"].contains(k.value) ? r.height / 2 : 7.0
            if !(page == .numeric && k.x == 0 && k.y < 0.825 && !active.contains(k.value)) {
                if theme == .glass { drawGlassKey(r, special: isSpecial, active: active.contains(k.value), radius: max(round, 12)) }
                else { UIBezierPath(roundedRect: r, cornerRadius: round).fill() }
            }
            var symbol: String?
            switch k.value {
            case "shift": symbol = shifted || capsLocked ? "shift.fill" : "shift"
            case "delete": symbol = "delete"
            case "emoji": symbol = "emoji"
            case "space": symbol = page == .numeric ? "space" : nil
            case "return": symbol = returnLabel == "search" ? "search" : returnLabel == "↵" ? "return" : nil
            default: break
            }
            // Wide landscape cells must not enlarge glyphs past the row height.
            let scale = min(bounds.width / 428, bounds.height / 244)
            if let symbol = symbol {
                let side = min(r.width - 8, r.height - 8, 32 * scale)
                var image = AndroidStyle.icon(symbol, size: side)
                if theme == .glass {
                    let names = ["shift":"shift", "shift.fill":"shift.fill", "delete":"delete.left", "emoji":"face.smiling", "search":"magnifyingglass", "return":"return"]
                    if let name = names[symbol], let native = UIImage(systemName:name,withConfiguration:UIImage.SymbolConfiguration(pointSize:side*0.82,weight:.regular)) {
                        image = native.withTintColor(ink,renderingMode:.alwaysOriginal)
                    } else { image = image.withTintColor(ink,renderingMode:.alwaysOriginal) }
                }
                let fit = min(side/image.size.width,side/image.size.height)
                let size = CGSize(width:image.size.width*fit,height:image.size.height*fit)
                image.draw(in:CGRect(x:r.midX-size.width/2,y:r.midY-size.height/2,width:size.width,height:size.height))
            } else if k.value == "numeric" {
                let size = 14 * scale, h = 15 * scale
                drawText("1 2", in: CGRect(x:r.minX,y:r.midY-h,width:r.width,height:h),size:size)
                drawText("3 4", in: CGRect(x:r.minX,y:r.midY,width:r.width,height:h),size:size)
            } else {
                let small = ["ABC", "?123", "!?#", "=\\<"].contains(k.value)
                let digit = k.value.count == 1 && k.value.first!.isNumber
                let size: CGFloat = small ? 17 : page == .numeric ? (digit ? 38 : 21) : page == .alphabet ? (k.y == 0 ? 29 : 32) : 28
                drawText(label(k.value), in: r, size: size * scale)
            }
        }
        for f in fingers.values {
            if f.canSwipe && f.points.count > 2 {
                let path = UIBezierPath(); path.move(to: f.points[0]); f.points.dropFirst().forEach { path.addLine(to: $0) }
                UIColor.systemBlue.withAlphaComponent(0.6).setStroke(); path.lineWidth = 5; path.lineCapStyle = .round; path.stroke()
            }
            if popups, f.key.count == 1, !f.repeated, let spec = specs.first(where: { $0.value == f.key }) {
                let cell = cell(spec)
                let r = CGRect(x: min(max(cell.midX - 24, 1), bounds.width - 49), y: max(0, cell.minY - 49), width: 48, height: 58)
                if theme == .glass { drawGlassKey(r,special:false,active:true,radius:12) }
                else { UIColor(red:0.40,green:0.44,blue:0.53,alpha:1).setFill(); UIBezierPath(roundedRect:r,cornerRadius:10).fill() }
                drawText(label(f.key), in: r, size: 31)
            }
        }
    }
    private func drawGlassKey(_ rect: CGRect, special: Bool, active: Bool, radius: CGFloat) {
        let path = UIBezierPath(roundedRect:rect,cornerRadius:radius)
        let dark = traitCollection.userInterfaceStyle == .dark
        guard let context = UIGraphicsGetCurrentContext() else { return }
        if UIAccessibility.isReduceTransparencyEnabled {
            (active ? UIColor.tertiarySystemFill : UIColor.secondarySystemBackground).setFill(); path.fill()
        } else {
            context.saveGState()
            context.setShadow(offset:CGSize(width:0,height:1),blur:2,color:UIColor.black.withAlphaComponent(dark ? 0.18 : 0.08).cgColor)
            UIColor.white.withAlphaComponent(dark ? 0.055 : 0.32).setFill(); path.fill()
            context.restoreGState(); context.saveGState(); path.addClip()
            let top = active ? UIColor.systemBlue.withAlphaComponent(dark ? 0.46 : 0.28) : UIColor.white.withAlphaComponent(dark ? (special ? 0.20 : 0.13) : (special ? 0.45 : 0.70))
            let bottom = active ? UIColor.systemBlue.withAlphaComponent(0.18) : UIColor.white.withAlphaComponent(dark ? 0.025 : 0.20)
            if let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[top.cgColor,bottom.cgColor] as CFArray,locations:[0,1]) {
                context.drawLinearGradient(gradient,start:CGPoint(x:rect.midX,y:rect.minY),end:CGPoint(x:rect.midX,y:rect.maxY),options:[])
            }
            context.restoreGState()
        }
        UIColor.white.withAlphaComponent(dark ? 0.22 : 0.75).setStroke(); path.lineWidth = 0.6; path.stroke()
    }
    private func drawText(_ text: String, in rect: CGRect, size: CGFloat) {
        let style = NSMutableParagraphStyle(); style.alignment = .center
        let attr: [NSAttributedString.Key: Any] = [.font: theme == .glass ? UIFont.systemFont(ofSize:size,weight:.regular) : AndroidStyle.font(size), .foregroundColor: ink, .paragraphStyle: style]
        let s = text as NSString
        let h = s.boundingRect(with: CGSize(width: rect.width, height: 100), options: .usesLineFragmentOrigin, attributes: attr, context: nil).height
        s.draw(in: CGRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h + 2), withAttributes: attr)
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let p = touch.location(in: self)
            guard let k = key(at: p) else { continue }
            if !fingers.isEmpty { for id in Array(fingers.keys) { fingers[id]?.canSwipe = false } }
            let letter = k.value.count == 1 && k.value.first!.isLetter
            fingers[ObjectIdentifier(touch)] = Finger(ticket: order.begin(), key: k.value, points: [p], canSwipe: letter && page == .alphabet && fingers.isEmpty && swipeEnabled)
        }
        if repeatTimer == nil {
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in self?.repeatDelete() }
        }
        setNeedsDisplay()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard var f = fingers[id] else { continue }
            let samples = event?.coalescedTouches(for: touch) ?? [touch]
            for sample in samples {
                let p = sample.location(in: self)
                if f.points.last!.distance(p) > 2 { f.points.append(p) }
            }
            if f.key == "space", fingers.count == 1, let first = f.points.first, let last = f.points.last {
                let steps = Int((last.x - first.x) / 12)
                if abs(last.x - first.x) > 18 { if !f.repeated { dispatch(order.cancel(f.ticket)) }; onCursor?(steps - f.cursorSteps); f.cursorSteps = steps; f.repeated = true }
            }
            fingers[id] = f
        }
        setNeedsDisplay()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, cancelled: false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, cancelled: true) }
    private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard let f = fingers.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            if f.repeated { continue }
            if cancelled { dispatch(order.cancel(f.ticket)); continue }
            let length = zip(f.points, f.points.dropFirst()).reduce(CGFloat.zero) { $0 + $1.0.distance($1.1) }
            if f.canSwipe && length > bounds.width * 0.18 && f.points.count > 4 {
                let path = f.points.map { StrokePoint(x: $0.x / bounds.width, y: $0.y / bounds.height) }
                dispatch(order.finish(f.ticket, value: .swipe(path)))
            } else { dispatch(order.finish(f.ticket, value: .key(f.key))) }
        }
        if fingers.isEmpty { repeatTimer?.invalidate(); repeatTimer = nil }
        setNeedsDisplay()
    }
    private func repeatDelete() {
        for id in Array(fingers.keys) {
            guard fingers.count == 1, var f = fingers[id], f.key == "delete", Date().timeIntervalSince(f.started) > 0.4 else { continue }
            if !f.repeated { dispatch(order.finish(f.ticket, value: .key("delete"))); f.repeated = true; fingers[id] = f }
            else { onKey?("delete") }
        }
    }
    private func dispatch(_ inputs: [Input]) {
        for input in inputs { switch input { case .key(let k): onKey?(k); case .swipe(let p): onSwipe?(p) } }
    }
    override func layoutSubviews() { super.layoutSubviews(); rebuildAccessibility() }
    private func rebuildAccessibility() {
        accessibilityElements = specs.map { k in
            let e = KeyAccessibility(accessibilityContainer: self)
            e.accessibilityLabel = k.value == "space" ? "Space" : k.value == "return" ? "Return" : k.value == "delete" ? "Delete" : label(k.value)
            e.accessibilityIdentifier = "key_\(k.value)"
            e.accessibilityTraits = .keyboardKey
            e.accessibilityFrameInContainerSpace = cell(k)
            e.activate = { [weak self] in self?.onKey?(k.value) }
            return e
        }
    }
}
private extension CGPoint { func distance(_ b: CGPoint) -> CGFloat { hypot(x - b.x, y - b.y) } }
private final class KeyAccessibility: UIAccessibilityElement {
    var activate: (() -> Void)?
    override func accessibilityActivate() -> Bool { activate?(); return true }
}
