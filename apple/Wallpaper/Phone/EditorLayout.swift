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
            DispatchQueue.main.async {
                if let screen = window.windowScene?.screen { Screens.keep(display, on: screen) }
                self.found(display)
            }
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
    /// How far the sheet of glass under the controls is from the display's edges, on a full preview.
    static let margin: CGFloat = 12
    /// The least radius of the sheet's corners. At a fold's hinge the display's are nearly square, and so are these.
    let least: CGFloat
    let sheet: CGRect
    let preview: CGRect
    /// The width the preview of the largest screen has, which a smaller one's color picker can use too.
    let widest: CGFloat
    let shape: UnevenRoundedRectangle
    let buttons: CGPoint
    let controls: CGRect

    /// Where the end colors' dots are down the preview, to their centers, and the lowest the picker goes.
    let dots: (top: CGFloat, bottom: CGFloat)
    let foot: CGFloat
    /// Where the middle color's dot goes. On a full preview it stays between the others, clear of the controls.
    let middles: ClosedRange<CGFloat>

    /// `rows` is how many sliders are over the effects. `full` has the preview fill the display, under the other parts. `other` is another screen to preview.
    init(_ display: Display, rows: Int, full: Bool, other: Screen? = nil) {
        let (size, insets) = (display.size, display.insets)
        let wide = size.width >= 600
        let side: CGFloat = size.width < 440 ? 24 : 32
        let edge: CGFloat = 24
        let top = max(insets.top + 2, wide || size.width >= 440 ? 32 : 24)
        let height = EffectControls.height(rows: rows)
        // On a full preview the controls are inside the sheet, clear of its corners.
        let foot = size.height - height - (full ? Self.margin + 16 : 28)
        let shown = full ? size : other?.held(as: size) ?? size
        // Room for the buttons at the right, and as much at the left where the preview is centered.
        let room = wide ? size.width - 2 * (edge + Self.button + 20) : size.width - side - edge - Self.button - 16
        // One scale for every screen, so a smaller one is as much smaller here as it is in the hand.
        let largest = Screens.largest(size)
        let scale = full ? 1 : min((foot - 20 - top) / largest.height, room / largest.width)
        widest = full ? size.width : largest.width * scale
        let drawn = CGSize(width: shown.width * scale, height: shown.height * scale)
        preview = full ? CGRect(origin: .zero, size: size) : CGRect(origin: CGPoint(x: wide ? (size.width - drawn.width) / 2 : side, y: top), size: drawn)
        let inset: CGFloat = drawn.height < 300 ? 24 : 44
        // The controls of a wide display are clear of the dots.
        dots = full ? (top + 20, wide ? size.height - 44 : foot - 48) : (inset, drawn.height - inset)
        middles = full ? dots.top...dots.bottom : 0...drawn.height
        self.foot = full ? foot - 28 : drawn.height - 30
        let r = full ? display.radii : other?.radii ?? display.radii
        shape = UnevenRoundedRectangle(cornerRadii: .init(topLeading: r.topLeading * scale, bottomLeading: r.bottomLeading * scale,
                                                          bottomTrailing: r.bottomTrailing * scale, topTrailing: r.topTrailing * scale), style: .continuous)
        // A safe area at the right alone is a fold's, with its camera at the top.
        buttons = CGPoint(x: size.width - edge - Self.button, y: insets.right > insets.left ? max(top, 87) : top)
        let width = wide ? min(440, size.width - 2 * side) : size.width - (full ? 2 * (Self.margin + 20) : side + edge)
        controls = CGRect(x: wide ? (size.width - width) / 2 : full ? Self.margin + 20 : side, y: foot, width: width, height: height)
        least = wide ? 28 : 8
        sheet = CGRect(x: controls.minX - 20, y: foot - 16, width: width + 40, height: height + 32)
    }
}
