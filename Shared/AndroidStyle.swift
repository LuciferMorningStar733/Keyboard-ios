import UIKit
import CoreText

/// Android typography plus small original vector drawings. No SF-symbol glyph
/// substitutions for the photographed alphabet, symbols or calculator controls.
enum AndroidStyle {
    static let ink = UIColor(red: 0.88, green: 0.92, blue: 0.98, alpha: 1)
    private static let registered: Void = {
        if let url = Bundle.main.url(forResource: "Roboto-Regular", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()
    static func font(_ size: CGFloat) -> UIFont {
        _ = registered
        return UIFont(name: "Roboto-Regular", size: size) ?? .systemFont(ofSize: size)
    }
    static func icon(_ name: String, size: CGFloat = 28) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let c = ctx.cgContext; c.scaleBy(x: size / 24, y: size / 24)
            ink.setStroke(); ink.setFill()
            let p = UIBezierPath(); p.lineWidth = 1.8; p.lineJoinStyle = .round; p.lineCapStyle = .round
            func lines(_ a: [CGPoint], close: Bool = false) {
                guard let first = a.first else { return }; p.move(to: first); a.dropFirst().forEach { p.addLine(to: $0) }; if close { p.close() }
            }
            switch name {
            case "shift", "shift.fill":
                lines([CGPoint(x: 3,y: 12),CGPoint(x: 12,y: 3),CGPoint(x: 21,y: 12),CGPoint(x: 16,y: 12),CGPoint(x: 16,y: 21),CGPoint(x: 8,y: 21),CGPoint(x: 8,y: 12)], close: true)
                name.hasSuffix("fill") ? p.fill() : p.stroke()
            case "delete":
                lines([CGPoint(x: 2,y: 12),CGPoint(x: 8,y: 5),CGPoint(x: 22,y: 5),CGPoint(x: 22,y: 19),CGPoint(x: 8,y: 19)], close: true)
                lines([CGPoint(x: 11,y: 9),CGPoint(x: 17,y: 15)]); lines([CGPoint(x: 17,y: 9),CGPoint(x: 11,y: 15)]); p.stroke()
            case "emoji":
                UIBezierPath(ovalIn: CGRect(x: 3,y: 3,width: 18,height: 18)).withStroke(1.8)
                for x in [8.0,16.0] { UIBezierPath(ovalIn: CGRect(x: x-1,y: 7.5,width: 2,height: 2.8)).fill() }
                p.move(to: CGPoint(x: 7,y: 13)); p.addQuadCurve(to: CGPoint(x: 17,y: 13), controlPoint: CGPoint(x: 12,y: 21)); p.stroke()
            case "search":
                UIBezierPath(ovalIn: CGRect(x: 3,y: 2,width: 13,height: 13)).withStroke(1.8)
                lines([CGPoint(x: 14,y: 14),CGPoint(x: 22,y: 22)]); p.stroke()
            case "mic":
                UIBezierPath(roundedRect: CGRect(x: 9,y: 2,width: 6,height: 12), cornerRadius: 3).fill()
                p.move(to: CGPoint(x: 5.5,y: 10)); p.addCurve(to: CGPoint(x: 18.5,y: 10), controlPoint1: CGPoint(x: 5.5,y: 21), controlPoint2: CGPoint(x: 18.5,y: 21)); lines([CGPoint(x: 12,y: 18),CGPoint(x: 12,y: 22)]); p.stroke()
            case "tools":
                for x in [3.0,13.0] { for y in [3.0,13.0] { UIBezierPath(roundedRect: CGRect(x:x,y:y,width:8,height:8),cornerRadius:2).fill() } }
            case "clipboard":
                UIBezierPath(roundedRect: CGRect(x: 5,y: 4,width: 14,height: 18),cornerRadius:1).withStroke(1.8)
                UIBezierPath(roundedRect: CGRect(x: 9,y: 2,width: 6,height: 4),cornerRadius:1).fill()
                for y in [10.0,14.0,18.0] { lines([CGPoint(x:8,y:y),CGPoint(x:16,y:y)]) }; p.stroke()
            case "translate":
                UIBezierPath(roundedRect: CGRect(x: 2,y: 2,width: 13,height: 16),cornerRadius:1.5).withStroke(1.8)
                UIBezierPath(roundedRect: CGRect(x: 10,y: 6,width: 12,height: 16),cornerRadius:1.5).withStroke(1.8)
                ("G" as NSString).draw(at: CGPoint(x: 4,y: 3),withAttributes:[.font:font(11),.foregroundColor:ink])
                ("文" as NSString).draw(at: CGPoint(x: 12,y: 9),withAttributes:[.font:font(9),.foregroundColor:ink])
            case "space":
                lines([CGPoint(x:5,y:9),CGPoint(x:5,y:14),CGPoint(x:19,y:14),CGPoint(x:19,y:9)]); p.stroke()
            case "return":
                lines([CGPoint(x:20,y:5),CGPoint(x:20,y:14),CGPoint(x:4,y:14),CGPoint(x:9,y:9)]); lines([CGPoint(x:4,y:14),CGPoint(x:9,y:19)]); p.stroke()
            default: break
            }
        }.withRenderingMode(.alwaysOriginal)
    }
}
private extension UIBezierPath {
    func withStroke(_ width: CGFloat) { lineWidth = width; lineJoinStyle = .round; stroke() }
}
