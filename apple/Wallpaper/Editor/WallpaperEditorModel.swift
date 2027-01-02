import SwiftUI
import WallpaperKit

/// What the editor has chosen so far. Each change is saved.
@MainActor @Observable
final class WallpaperEditorModel {
    enum Stop { case top, middle, bottom }

    enum Second: String, CaseIterable {
        case solid = "Solid", auto = "Auto", custom = "Custom"
    }

    /// Which of the wallpaper's two looks is being edited.
    enum Side: String, CaseIterable { case light = "Light", dark = "Dark" }

    /// Where Dark Mode's colors come from.
    enum DarkColors: String, CaseIterable { case auto = "Automatic", same = "Same as Light", custom = "Custom" }

    /// The colors of the side being edited, alone; the wash is beside them.
    private(set) var spec: ColorWallpaper.Spec
    private(set) var stop = Stop.top
    /// The color as the field holds it, kept beside the color so black and the grays remember their hue.
    private(set) var pick: ColorWallpaper.Pick
    private(set) var photo: Data?
    /// The photo's address, if it came from the web. A link can have only that.
    private(set) var source: String?
    /// The photo at the most pixels the preview needs.
    private(set) var small: CGImage?
    private(set) var wash: PhotoWash.Wash
    /// What part of the photo shows.
    private(set) var photoPlace: PhotoPlace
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
    /// The light colors while the dark ones are edited.
    private var light: ColorWallpaper.Spec?
    /// Dark Mode's colors as last chosen; `dark` has an edit since.
    private var chosenDark: WallpaperStore.Dark

    init(_ kept: WallpaperStore.Kept) {
        var spec = kept.spec
        motion = kept.motion
        seconds = kept.seconds
        chosenDark = kept.dark
        photoPlace = kept.place
        source = kept.source
        let kept = (wash: spec.wash, photo: kept.photo)
        spec.wash = nil
        self.spec = spec
        pick = ColorWallpaper.pick(spec.first, hue: spec.first.h)
        wash = kept.wash.flatMap { $0.blend == .none ? nil : $0 } ?? PhotoWash.Wash(.tint, amount: kept.photo == nil ? nil : 0, saturation: kept.wash?.saturation ?? 1, blur: kept.wash?.blur ?? 1)
        if let data = kept.photo { show(data) }
        photoVersion = 0
    }

    var side: Side {
        get { light == nil ? .light : .dark }
        set {
            guard newValue != side else { return }
            let next: ColorWallpaper.Spec
            if newValue == .dark {
                next = colors(chosenDark, from: spec)
                light = spec
            } else {
                chosenDark = dark
                next = lightSpec
                light = nil
            }
            open(next)
        }
    }

    /// Where the dark colors come from. Editing them makes them Custom.
    var darkColors: DarkColors {
        get {
            switch dark {
            case .auto: .auto
            case .same: .same
            case .custom: .custom
            }
        }
        set {
            guard newValue != darkColors else { return }
            switch newValue {
            case .auto: chosenDark = .auto
            case .same: chosenDark = .same
            case .custom: chosenDark = .custom(colorsOnly(side == .dark ? spec : colors(dark, from: spec)))
            }
            if side == .dark { open(colors(chosenDark, from: lightSpec)) }
        }
    }

    /// The light colors, with the surface both sides share.
    private var lightSpec: ColorWallpaper.Spec {
        light?.surfaced(as: spec) ?? spec
    }

    private var dark: WallpaperStore.Dark {
        guard side == .dark else { return chosenDark }
        if case .custom = chosenDark { return .custom(colorsOnly(spec)) }
        return spec == colors(chosenDark, from: lightSpec) ? chosenDark : .custom(colorsOnly(spec))
    }

    private func colors(_ dark: WallpaperStore.Dark, from light: ColorWallpaper.Spec) -> ColorWallpaper.Spec {
        WallpaperStore.Kept(spec: light, photo: photo, dark: dark).shown(dark: true).spec
    }

    private func colorsOnly(_ spec: ColorWallpaper.Spec) -> ColorWallpaper.Spec {
        spec.surfaced(as: nil)
    }

    private func open(_ next: ColorWallpaper.Spec) {
        spec = next
        left = nil
        choose(.top)
    }

    /// Changes the photo. Automatic dark colors differ with and without one, so they are worked out again.
    private func changePhoto(_ change: () -> Void) {
        let was = dark
        change()
        guard side == .dark else { return }
        chosenDark = was
        if case .custom = was { return }
        open(colors(was, from: lightSpec))
    }

    /// The light colors with the wash, when there is a photo to wash. A bare photo keeps its wash: the line says there is a photo.
    var look: ColorWallpaper.Spec {
        var look = lightSpec
        look.wash = photo == nil ? nil : wash
        return look
    }

    var kept: WallpaperStore.Kept { .init(spec: look, photo: photo, source: source, place: photoPlace, motion: motion, seconds: seconds, dark: dark) }

    /// The light side as a link. A photo from this device can't be in one.
    var link: WallpaperLink {
        guard photo != nil, let source else { return WallpaperLink(spec: lightSpec) }
        return WallpaperLink(spec: look, image: source, place: photoPlace)
    }

    var leavesPhotoOut: Bool { photo != nil && source == nil }

    /// The side being edited, as it is drawn.
    var shown: WallpaperStore.Kept { kept.shown(dark: side == .dark) }

    /// What a save depends on.
    struct Version: Equatable {
        let look: ColorWallpaper.Spec
        let motion: WallpaperStore.Motion
        let seconds: Double
        let photo: Int
        let place: PhotoPlace
        let dark: WallpaperStore.Dark
        /// The preview's; a save has both sides.
        var side: Side
    }

    var version: Version { Version(look: look, motion: motion, seconds: seconds, photo: photoVersion, place: photoPlace, dark: dark, side: side) }

    /// What was last saved.
    private(set) var saved: Version?
    private let saver = WallpaperStore.Saver()

    /// Saves once the changes pause.
    func save() async {
        var version = version
        version.side = .light
        guard let last = saved else { saved = version; return }
        guard version != last else { return }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        do {
            try await saver.save(kept, photoChanged: version.photo != last.photo)
            saved = version
        } catch { problem = "The settings weren't saved. \(error.localizedDescription)" }
    }

    /// Saves what is chosen now.
    func saveNow() async throws { try await saver.save(kept, photoChanged: true) }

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
        spec = WallpaperPalettes.random(spec, recolor: has(.photo) && blend == .duotone)
        choose(.top)
    }

    func swap() {
        guard spec.gradient else { return }
        spec = spec.swapped
        choose(stop)
    }

    /// Puts the lighter color on top in both looks, so a photo new in Recolor isn't a negative.
    private func lightTop() {
        chosenDark = dark
        if case .custom(let colors) = chosenDark { chosenDark = .custom(colors.lightTop) }
        if let light {
            self.light = light.lightTop
            spec = colors(chosenDark, from: lightSpec)
        } else {
            spec = spec.lightTop
        }
        choose(stop)
    }

    /// What is on the colors, each added and taken off by itself.
    enum Effect { case photo, texture, curve, highlight, motion }

    func has(_ effect: Effect) -> Bool {
        switch effect {
        case .curve: spec.curve != nil
        case .photo: photo != nil
        case .texture: spec.texture != nil
        case .highlight: spec.reflect != nil
        // A photo stays still.
        case .motion: photo == nil && motion != .still
        }
    }

    /// Light shows on a slope, and a flat sheet has none.
    var lights: Bool { spec.texture != nil || spec.curve != nil }

    /// Whether there is a photo, or one turned off that can be turned on again.
    var holdsPhoto: Bool { photo != nil || off.photo != nil }

    /// Adds an effect as it last was. A photo is added only if one was turned off; `load` takes one chosen.
    func add(_ effect: Effect) {
        guard !has(effect) else { return }
        switch effect {
        case .curve: spec.curve = off.curve
        case .photo:
            guard let last = off.photo else { return }
            changePhoto { (photo, source, small) = (last.data, last.source, last.small) }
            photoVersion += 1
        case .texture: spec.texture = off.texture
        case .highlight where off.highlight != nil: (spec.reflect, spec.light) = (off.highlight?.reflect, off.highlight?.light)
        // As much as suits the texture: glass and metal shine more than cloth.
        case .highlight: spec.reflect = spec.texture.map(\.kind.shine).flatMap { $0 > 0 ? $0 : nil } ?? 0.5
        case .motion: motion = off.motion
        }
    }

    func remove(_ effect: Effect) {
        guard has(effect) else { return }
        switch effect {
        case .curve:
            if let curve = spec.curve { off.curve = curve }
            spec.curve = nil
        case .photo:
            if let photo, let small { off.photo = (photo, source, small) }
            changePhoto { (photo, source, small) = (nil, nil, nil) }
            photoVersion += 1
        case .texture:
            if let texture = spec.texture { off.texture = texture }
            spec.texture = nil
        case .highlight:
            if let reflect = spec.reflect { off.highlight = (reflect, spec.light) }
            (spec.reflect, spec.light) = (nil, nil)
        case .motion:
            off.motion = motion
            motion = .still
        }
    }

    /// What each effect was when it was turned off, or what it starts as.
    private struct Off {
        var photo: (data: Data, source: String?, small: CGImage)?
        var texture = WallpaperTexture.Texture(.damask)
        var curve = WallpaperCurve.Curve(.vertical, amount: 0.5)
        var highlight: (reflect: Double, light: SIMD2<Double>?)?
        var motion = WallpaperStore.Motion.drift
    }
    private var off = Off()

    /// The texture's kind; another keeps the depth and size there are.
    var texture: WallpaperTexture.Kind {
        get { (spec.texture ?? off.texture).kind }
        set { spec.texture?.kind = newValue }
    }

    /// The way the sheet bends; another bends it as much.
    var axis: WallpaperCurve.Axis {
        get { (spec.curve ?? off.curve).axis }
        set { spec.curve?.axis = newValue }
    }

    /// How the colors move, or would.
    var moves: WallpaperStore.Motion {
        get { has(.motion) ? motion : off.motion }
        set { motion = newValue }
    }

    var bend: Double {
        get { (spec.curve ?? off.curve).amount }
        set { spec.curve?.amount = min(max(newValue, WallpaperCurve.range.lowerBound), WallpaperCurve.range.upperBound) }
    }

    var reflect: Double {
        get { spec.reflect ?? off.highlight?.reflect ?? 0 }
        set { if spec.reflect != nil { spec.reflect = newValue } }
    }

    /// Where the light is, 0 to 1 across and down. Until it is moved, it is at the left, as far down as the gradient is lightest.
    var lamp: SIMD2<Double> {
        get { spec.light ?? SIMD2(0.12, min(max(WallpaperTexture.Light(spec).height, 0.08), 0.92)) }
        set { spec.light = newValue.clamped(lowerBound: SIMD2(), upperBound: SIMD2(repeating: 1)) }
    }

    /// The photo's size where it is drawn in a preview of `size`, at a zoom.
    private func canvas(_ size: CGSize) -> CGSize {
        // A bent photo is drawn larger, to reach the edges.
        let needs = WallpaperCurve.needs(spec.curve, width: max(Int(size.width), 1), height: max(Int(size.height), 1))
        return CGSize(width: needs.width, height: needs.height)
    }

    /// Moves the photo from where it was at `start` by a drag across a preview of `size`.
    func move(photoFrom start: PhotoPlace, by drag: CGSize, in size: CGSize) {
        guard let small else { return }
        photoPlace = start.moved(by: drag, CGSize(width: small.width, height: small.height), covering: canvas(size))
    }

    /// Makes the photo `times` as large as it was at `start` and turns it by `degrees`, keeping what is at `point` of a preview of `size` there.
    func pinch(photoFrom start: PhotoPlace, by times: Double, turned degrees: Double = 0, at point: CGPoint, in size: CGSize) {
        guard let small else { return }
        photoPlace = start.pinched(times, turned: degrees, at: CGSize(width: point.x - size.width / 2, height: point.y - size.height / 2),
                                   CGSize(width: small.width, height: small.height), covering: canvas(size))
    }

    var depth: Double {
        get { (spec.texture ?? off.texture).depth }
        set { spec.texture?.depth = newValue }
    }

    var size: Double {
        get { (spec.texture ?? off.texture).size }
        set { spec.texture?.size = min(max(newValue, WallpaperTexture.sizeRange.lowerBound), WallpaperTexture.sizeRange.upperBound) }
    }

    var blend: PhotoWash.Blend {
        get { wash.blend }
        set {
            strengths[wash.blend] = wash.amount
            wash = PhotoWash.Wash(newValue, amount: strengths[newValue], saturation: wash.saturation, blur: wash.blur)
        }
    }

    var strength: Double {
        get { wash.amount }
        set { wash.amount = newValue }
    }

    /// How much of its own blur the texture has over the photo.
    var blur: Double {
        get { wash.blur }
        set { wash.blur = min(max(newValue, PhotoWash.blurRange.lowerBound), PhotoWash.blurRange.upperBound) }
    }

    /// Puts a photo chosen here behind the texture, if there is one, in another photo's place: it starts as Duotone, whole, with the lighter color on top.
    func load(_ data: Data) {
        guard show(data) else { return }
        source = nil
        lightTop()
        strengths = [:]
        photoPlace = .init()
        wash = PhotoWash.Wash(.duotone, amount: 1)
    }

    /// Puts a link's image behind its colors, as the link has it.
    func load(_ data: Data, from link: WallpaperLink) {
        guard let washed = link.spec.wash, show(data) else { return }
        source = link.image
        strengths = [:]
        photoPlace = link.place
        // No blend isn't offered, and one of no strength looks the same.
        wash = washed.blend == .none ? .init(.tint, amount: 0, saturation: washed.saturation, blur: washed.blur) : washed
    }

    @discardableResult
    private func show(_ data: Data) -> Bool {
        guard let image = WallpaperPicture.photo(data, covering: 480) else {
            problem = "That file isn't a picture Artifact Wallpaper can read."
            return false
        }
        problem = nil
        off.photo = nil
        changePhoto {
            photo = data
            small = image
        }
        photoVersion += 1
        return true
    }
}
