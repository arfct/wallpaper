import SwiftUI
import WallpaperKit

/// What the editor has chosen so far. Each change is saved.
@MainActor @Observable
final class WallpaperEditorModel {
    enum Stop { case top, middle, bottom }

    enum Second: String, CaseIterable {
        case solid = "Solid", auto = "Auto", custom = "Custom"
    }

    /// The colors alone; the wash is beside them.
    private(set) var spec: ColorWallpaper.Spec
    private(set) var stop = Stop.top
    /// The color as the field holds it, kept beside the color so black and the grays remember their hue.
    private(set) var pick: ColorWallpaper.Pick
    private(set) var photo: Data?
    /// The photo at the most pixels the preview needs.
    private(set) var small: CGImage?
    private(set) var wash: PhotoWash.Wash
    var motion: WallpaperStore.Motion
    var seconds: Double
    /// Counts the photos chosen and removed.
    private(set) var photoVersion = 0
    var problem: String?
    /// The saturation last touched along the field's bottom, where every one is black.
    private var touched: Double?
    /// The colors Custom had when it was left, and the color it left in their place: Custom brings them back while that one is unchanged.
    private var left: (spec: ColorWallpaper.Spec, color: ColorWallpaper.Oklch)?
    private var strengths: [PhotoWash.Blend: Double] = [:]

    init(_ kept: WallpaperStore.Kept) {
        var spec = kept.spec
        motion = kept.motion
        seconds = kept.seconds
        let kept = (wash: spec.wash, photo: kept.photo)
        spec.wash = nil
        self.spec = spec
        pick = ColorWallpaper.pick(spec.first, hue: spec.first.h)
        wash = kept.wash.flatMap { $0.blend == .none ? nil : $0 } ?? PhotoWash.Wash(.tint, amount: kept.photo == nil ? nil : 0, saturation: kept.wash?.saturation ?? 1)
        if let data = kept.photo { show(data) }
        photoVersion = 0
    }

    /// The colors with the wash, when there is a photo to wash. A bare photo keeps its wash: the line says there is a photo.
    var look: ColorWallpaper.Spec {
        var look = spec
        look.wash = photo == nil ? nil : wash
        return look
    }

    var kept: WallpaperStore.Kept { .init(spec: look, photo: photo, motion: motion, seconds: seconds) }

    /// What a save depends on.
    struct Version: Equatable {
        let look: ColorWallpaper.Spec
        let motion: WallpaperStore.Motion
        let seconds: Double
        let photo: Int
    }

    var version: Version { Version(look: look, motion: motion, seconds: seconds, photo: photoVersion) }

    /// What was last saved.
    private(set) var saved: Version?

    /// Saves once the changes pause.
    func save() async {
        let version = version
        guard let last = saved else { saved = version; return }
        guard version != last else { return }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        do {
            try WallpaperStore.save(kept, photoChanged: version.photo != last.photo)
            saved = version
        } catch { problem = "The settings weren't saved. \(error.localizedDescription)" }
    }

    var second: Second {
        get { !spec.gradient ? .solid : spec.second == nil ? .auto : .custom }
        set {
            let (from, was) = (spec, second)
            guard newValue != was else { return }
            if newValue == .custom {
                if let left, left.color == from.first {
                    (spec.first, spec.second, spec.mid, spec.bias) = (left.spec.first, left.spec.second, left.spec.mid, left.spec.bias)
                } else if from.isAuto {
                    spec = from.chosen
                } else {
                    spec.second = from.bottom
                }
            } else {
                // Auto's one color is the middle of its gradient.
                if newValue == .auto && was == .custom { spec.first = ColorWallpaper.color(from, at: from.bias) }
                (spec.second, spec.mid, spec.bias) = (nil, nil, 0.5)
            }
            spec.gradient = newValue != .solid
            if was == .custom { left = (from, spec.first) }
            choose(newValue == .custom ? .bottom : .top)
        }
    }

    var middleColor: ColorWallpaper.Oklch { spec.middle ?? ColorWallpaper.color(spec, at: spec.bias) }

    func choose(_ next: Stop) {
        stop = next
        let color: ColorWallpaper.Oklch
        switch next {
        case .top: color = spec.first
        case .bottom: color = spec.gradient ? spec.bottom : spec.first
        case .middle:
            color = middleColor
            spec.mid = color
        }
        pick = ColorWallpaper.pick(color, hue: pick.h)
    }

    /// Where the color is on the field.
    var place: ColorWallpaper.Hsv {
        var at = ColorWallpaper.hsv(pick.color, hue: pick.h)
        if at.v < 1e-3, let touched { at.s = touched }
        return at
    }

    func move(s: Double, v: Double) {
        touched = s
        take(ColorWallpaper.pick(ColorWallpaper.okhsv(pick.h, s, v), hue: pick.h), hue: pick.h)
    }

    func move(hue: Double) {
        let at = place
        take(ColorWallpaper.pick(ColorWallpaper.okhsv(hue, at.s, at.v), hue: hue), hue: hue)
    }

    private func take(_ next: ColorWallpaper.Pick, hue: Double) {
        pick = next
        pick.h = hue
        let color = pick.color
        switch stop {
        case .top: spec.first = color
        case .middle: spec.mid = color
        case .bottom:
            spec.gradient = true
            spec.second = color
        }
    }

    func move(bias: Double) {
        if stop != .middle { choose(.middle) }
        spec.bias = min(max(bias, ColorWallpaper.biasRange.lowerBound), ColorWallpaper.biasRange.upperBound)
    }

    func removeMiddle() {
        spec.mid = nil
        spec.bias = 0.5
        choose(.bottom)
    }

    /// Puts another palette in the colors' place, over the same texture or photo.
    func randomize() {
        spec = WallpaperPalettes.random(spec)
        choose(.top)
    }

    /// The last texture there was, which Texture brings back.
    private var lastTexture = WallpaperTexture.Texture(.damask)

    /// The texture's kind; another keeps the depth and size there are.
    var texture: WallpaperTexture.Kind {
        get { (spec.texture ?? lastTexture).kind }
        set { spec.texture?.kind = newValue }
    }

    /// Puts a texture in the photo's place.
    func addTexture() {
        if photo != nil { removePhoto() }
        if spec.texture == nil { spec.texture = lastTexture }
    }

    func removeTexture() {
        if let texture = spec.texture { lastTexture = texture }
        spec.texture = nil
    }

    var depth: Double {
        get { spec.texture?.depth ?? 0 }
        set { spec.texture?.depth = newValue }
    }

    var size: Double {
        get { spec.texture?.size ?? 1 }
        set { spec.texture?.size = newValue }
    }

    var blend: PhotoWash.Blend {
        get { wash.blend }
        set {
            strengths[wash.blend] = wash.amount
            wash = PhotoWash.Wash(newValue, amount: strengths[newValue], saturation: wash.saturation)
        }
    }

    var strength: Double {
        get { wash.amount }
        set { wash.amount = newValue }
    }

    /// Puts a photo chosen here in the texture's place, or another photo's: it starts as Duotone, whole.
    func load(_ data: Data) {
        guard show(data) else { return }
        strengths = [:]
        wash = PhotoWash.Wash(.duotone, amount: 1)
    }

    @discardableResult
    private func show(_ data: Data) -> Bool {
        guard let image = WallpaperPicture.photo(data, covering: 480) else {
            problem = "That file isn't a picture Artifact Wallpaper can read."
            return false
        }
        problem = nil
        removeTexture()
        photo = data
        small = image
        photoVersion += 1
        return true
    }

    func removePhoto() {
        photo = nil
        small = nil
        photoVersion += 1
        wash = PhotoWash.Wash(.duotone, amount: 1)
        strengths = [:]
    }
}
