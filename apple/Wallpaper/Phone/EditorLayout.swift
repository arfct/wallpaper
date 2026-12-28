import SwiftUI
import UIKit

/// The display the app is on, as the system describes it: a fold's outer one has square corners at its hinge.
struct Display: Equatable {
    var size = CGSize.zero
    var insets = UIEdgeInsets.zero
    var radii = RectangleCornerRadii()
}

/// Reads the window's size, safe area and corners.
struct DisplayReader: UIViewRepresentable {
    @Binding var display: Display

    final class Reader: UIView {
        var found: (Display) -> Void = { _ in }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            cornerConfiguration = .corners(radius: .containerConcentric())
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let window else { return }
            let radii = RectangleCornerRadii(topLeading: effectiveRadius(corner: .topLeft), bottomLeading: effectiveRadius(corner: .bottomLeft),
                                             bottomTrailing: effectiveRadius(corner: .bottomRight), topTrailing: effectiveRadius(corner: .topRight))
            let display = Display(size: bounds.size, insets: window.safeAreaInsets, radii: radii)
            // Not while SwiftUI is laying out.
            DispatchQueue.main.async { self.found(display) }
        }
    }

    func makeUIView(context: Context) -> Reader { Reader() }
    func updateUIView(_ view: Reader, context: Context) {
        view.found = { if display != $0 { display = $0 } }
    }
}

/// Where the editor's parts are. On a phone the preview is at the left and the
/// controls run from its left edge to the buttons' right; on a wider display both are centered.
struct EditorLayout {
    static let button: CGFloat = 48
    let preview: CGRect
    let shape: UnevenRoundedRectangle
    let buttons: CGPoint
    let controls: CGRect

    /// `rows` is how many sliders are over the effects.
    init(_ display: Display, rows: Int) {
        let (size, insets) = (display.size, display.insets)
        let wide = size.width >= 600
        let side: CGFloat = size.width < 440 ? 24 : 32
        let edge: CGFloat = 24
        let top = max(insets.top + 2, wide || size.width >= 440 ? 32 : 24)
        let height = EffectControls.height(rows: rows)
        let foot = size.height - 28 - height
        // Room for the buttons at the right, and as much at the left where the preview is centered.
        let across = wide ? size.width - 2 * (edge + Self.button + 20) : size.width - side - edge - Self.button - 16
        let scale = min((foot - 20 - top) / size.height, across / size.width)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        preview = CGRect(origin: CGPoint(x: wide ? (size.width - drawn.width) / 2 : side, y: top), size: drawn)
        let r = display.radii
        shape = UnevenRoundedRectangle(cornerRadii: .init(topLeading: r.topLeading * scale, bottomLeading: r.bottomLeading * scale,
                                                          bottomTrailing: r.bottomTrailing * scale, topTrailing: r.topTrailing * scale), style: .continuous)
        // A safe area at the right alone is a fold's, with its camera at the top.
        buttons = CGPoint(x: size.width - edge - Self.button, y: insets.right > insets.left ? max(top, 87) : top)
        let width = wide ? min(440, size.width - 2 * side) : size.width - side - edge
        controls = CGRect(x: wide ? (size.width - width) / 2 : side, y: foot, width: width, height: height)
    }
}
