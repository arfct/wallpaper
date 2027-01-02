import SwiftUI
import WallpaperKit

/// Changes the effect selected by a drag or pinch on the preview: a texture's
/// size, a curve's bend, where the light is, and the photo's place, size and turn.
struct PreviewTouch: View {
    let model: WallpaperEditorModel
    let effect: WallpaperEditorModel.Effect
    let size: CGSize
    /// The size of the wallpaper, of which the preview shows the middle.
    let picture: CGSize

    /// What a drag or pinch began from.
    private struct Start {
        let at: CGPoint
        let translation: CGSize
        let texture: Double
        let bend: Double
        let place: PhotoPlace
        /// Whether a drag that bends goes sideways.
        var sideways = false
    }

    @State private var drag: Start?
    @State private var pinch: Start?
    /// These end with a gesture that is cancelled too.
    @GestureState private var dragging = false
    @GestureState private var pinching = false

    var body: some View {
        Color.clear.contentShape(Rectangle())
            .overlay(alignment: .topLeading) { if effect == .highlight { lamp } }
            .gesture(DragGesture(minimumDistance: effect == .highlight ? 0 : 6)
                .updating($dragging) { _, on, _ in on = true }
                .onChanged(dragged))
            .simultaneousGesture(MagnifyGesture().simultaneously(with: RotateGesture())
                .updating($pinching) { _, on, _ in on = true }
                .onChanged(pinched), isEnabled: effect == .texture || effect == .photo)
            .onChange(of: dragging) { if !dragging { drag = nil } }
            .onChange(of: pinching) { if !pinching { pinch = nil } }
            .modifier(Spoken(model: model, effect: effect, size: picture))
    }

    /// Where a point of the preview is on the wallpaper.
    private func whole(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + (picture.width - size.width) / 2, y: p.y + (picture.height - size.height) / 2) }

    /// Where the light is, or the edge it is past.
    private var lamp: some View {
        Image(systemName: "sun.max.fill").font(.system(size: 15, weight: .medium)).foregroundStyle(.black)
            .frame(width: 30, height: 30)
            .background(.white, in: .circle)
            .overlay { Circle().strokeBorder(.black.opacity(0.3), lineWidth: 0.5) }
            .position(x: min(max(model.lamp.x * picture.width - (picture.width - size.width) / 2, 0), size.width),
                      y: min(max(model.lamp.y * picture.height - (picture.height - size.height) / 2, 0), size.height))
            .allowsHitTesting(false)
    }

    private func start(_ at: CGPoint, _ translation: CGSize) -> Start {
        Start(at: at, translation: translation, texture: model.size, bend: model.bend, place: model.photoPlace)
    }

    private func dragged(_ value: DragGesture.Value) {
        // A pinch's first finger drags as well. The drag begins again from where the pinch leaves off.
        guard pinch == nil else { drag = nil; return }
        if drag == nil {
            var start = start(value.location, value.translation)
            if effect == .curve {
                start.sideways = abs(value.translation.width) > abs(value.translation.height)
                let way: WallpaperCurve.Axis = start.sideways ? .horizontal : .vertical
                // Another way of bending starts from flat. A ball and a pillow bend both ways, so stay as they are.
                if model.axis == .vertical || model.axis == .horizontal, model.axis != way {
                    start = Start(at: start.at, translation: start.translation, texture: start.texture, bend: 0, place: start.place, sideways: start.sideways)
                    model.bend = 0
                    model.axis = way
                }
            }
            drag = start
        }
        guard let drag else { return }
        let moved = CGSize(width: value.translation.width - drag.translation.width, height: value.translation.height - drag.translation.height)
        switch effect {
        case .texture:
            // It grows from the middle, so away from there is larger.
            func far(_ p: CGPoint) -> Double { max(hypot(p.x - size.width / 2, p.y - size.height / 2), 40) }
            model.size = drag.texture * far(value.location) / far(drag.at)
        case .curve:
            model.bend = drag.bend + (drag.sideways ? moved.width / size.width : -moved.height / size.height) * 2
        case .highlight:
            let at = whole(value.location)
            model.lamp = SIMD2(at.x / picture.width, at.y / picture.height)
        case .photo:
            model.move(photoFrom: drag.place, by: moved, in: picture)
        case .motion: break
        }
    }

    private func pinched(_ value: SimultaneousGesture<MagnifyGesture, RotateGesture>.Value) {
        guard let at = value.first?.startLocation ?? value.second?.startLocation else { return }
        let times = value.first?.magnification ?? 1
        let start = pinch ?? start(at, .zero)
        pinch = start
        if effect == .texture {
            model.size = start.texture * times
        } else {
            model.pinch(photoFrom: start.place, by: times, turned: value.second?.rotation.degrees ?? 0, at: whole(start.at), in: picture)
        }
    }
}

/// The same for VoiceOver. A texture's size and a curve's bend have sliders.
private struct Spoken: ViewModifier {
    let model: WallpaperEditorModel
    let effect: WallpaperEditorModel.Effect
    let size: CGSize

    func body(content: Content) -> some View {
        let element = content.accessibilityElement()
        switch effect {
        case .texture, .curve, .motion:
            element.accessibilityLabel("Preview")
        case .highlight:
            element.accessibilityLabel("Light")
                .accessibilityValue(says(model.lamp.x, model.lamp.y))
                .accessibilityAction(named: "Move Left") { model.lamp.x -= 0.1 }
                .accessibilityAction(named: "Move Right") { model.lamp.x += 0.1 }
                .accessibilityAction(named: "Move Up") { model.lamp.y -= 0.1 }
                .accessibilityAction(named: "Move Down") { model.lamp.y += 0.1 }
        case .photo:
            element.accessibilityLabel("Photo position")
                .accessibilityValue("\(says(model.photoPlace.x, model.photoPlace.y)), \(percent(model.photoPlace.zoom)) size\(turned)")
                .accessibilityAdjustableAction { pinch($0 == .increment ? 1.1 : 1 / 1.1) }
                .accessibilityAction(named: "Move Left") { move(-0.1, 0) }
                .accessibilityAction(named: "Move Right") { move(0.1, 0) }
                .accessibilityAction(named: "Move Up") { move(0, -0.1) }
                .accessibilityAction(named: "Move Down") { move(0, 0.1) }
                .accessibilityAction(named: "Turn Left") { pinch(1, -15) }
                .accessibilityAction(named: "Turn Right") { pinch(1, 15) }
        }
    }

    private func percent(_ number: Double) -> String { "\(Int((number * 100).rounded()))%" }
    private func says(_ x: Double, _ y: Double) -> String { "\(percent(x)) across, \(percent(y)) down" }
    private func move(_ x: Double, _ y: Double) { model.move(photoFrom: model.photoPlace, by: CGSize(width: x * size.width, height: y * size.height), in: size) }
    private var turned: String {
        let turn = Int(model.photoPlace.turn.rounded())
        return turn == 0 ? "" : ", turned \(turn)°"
    }
    private func pinch(_ times: Double, _ degrees: Double = 0) { model.pinch(photoFrom: model.photoPlace, by: times, turned: degrees, at: CGPoint(x: size.width / 2, y: size.height / 2), in: size) }
}
