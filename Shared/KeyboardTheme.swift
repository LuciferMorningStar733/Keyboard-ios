import UIKit

enum KeyboardTheme: String, CaseIterable {
    case reference, glass
    var title: String { self == .reference ? "Reference dark" : "Liquid Glass" }
}

/// One compositor material for the whole keyboard; keys are lightweight drawing.
/// No per-key blur views, continuous animation, or changes to the input surface.
final class KeyboardMaterialView: UIView {
    private let gradient = CAGradientLayer()
    private let material = UIVisualEffectView()
    var theme: KeyboardTheme = .reference { didSet { refresh() } }
    override init(frame: CGRect) {
        super.init(frame: frame); isUserInteractionEnabled = false
        layer.addSublayer(gradient); addSubview(material)
        material.isUserInteractionEnabled = false
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { NotificationCenter.default.removeObserver(self) }
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        gradient.frame = bounds; material.frame = bounds
        CATransaction.commit()
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection); refresh()
    }
    @objc private func refresh() {
        let glass = theme == .glass
        gradient.isHidden = !glass
        backgroundColor = glass ? .systemBackground : UIColor(red:0.10,green:0.11,blue:0.14,alpha:1)
        guard glass, !UIAccessibility.isReduceTransparencyEnabled else { material.effect = nil; return }
        let dark = traitCollection.userInterfaceStyle == .dark
        gradient.colors = dark ? [UIColor(red:0.09,green:0.14,blue:0.23,alpha:1).cgColor, UIColor(red:0.16,green:0.12,blue:0.25,alpha:1).cgColor, UIColor(red:0.06,green:0.20,blue:0.23,alpha:1).cgColor] : [UIColor(red:0.82,green:0.90,blue:0.97,alpha:1).cgColor, UIColor(red:0.93,green:0.88,blue:0.97,alpha:1).cgColor, UIColor(red:0.83,green:0.94,blue:0.94,alpha:1).cgColor]
        gradient.startPoint = CGPoint(x:0,y:0); gradient.endPoint = CGPoint(x:1,y:1)
        if #available(iOS 26.0, *) {
            let effect = UIGlassEffect(style: .regular)
            effect.isInteractive = false
            material.effect = effect
        } else { material.effect = UIBlurEffect(style: .systemChromeMaterial) }
    }
}
