import WallpaperKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Draws the wallpaper, on the desktop and in the app's preview. A still one
/// is the kit's picture. A moving one is a gradient Core Animation runs in
/// the window server. A surface on a moving one is more gradients over it,
/// each seen through one of the kit's masks. Main queue only.
final class WallpaperLayer {
    let root = CALayer()
    private let gradient = CAGradientLayer()
    /// One for each of `WallpaperTexture.Masks`, in its order.
    private let covers = (0..<5).map { _ in CAGradientLayer() }
    private let picture = CALayer()
    private var moving: [CAGradientLayer] { [gradient] + covers }
    /// What the masks were last drawn for.
    private var masked: Masks?

    private struct Masks: Equatable {
        let spec: ColorWallpaper.Spec
        let width: Int
        let height: Int
    }

    private var drawing = 0
    /// A fade is owed: a still drawn again before it was shown keeps it.
    private var fading = false
    private static let queue = DispatchQueue(label: "com.artifact.wallpaper.draw", qos: .userInitiated)
    private static let stops = 24
    private static let frames = 60
    #if os(macOS)
    /// A layer's y axis points up.
    private static let top = 1.0
    private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    #else
    private static let top = 0.0
    private static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    #endif

    init() {
        root.masksToBounds = true
        for layer in moving { root.addSublayer(layer) }
        for layer in covers {
            layer.isHidden = true
            layer.mask = CALayer()
        }
        root.addSublayer(picture)
        picture.contentsGravity = .resizeAspectFill
    }

    /// `fades` passes from the last look to this one. `live` keeps up with a look that is changing, at fewer pixels until it pauses.
    func show(_ kept: WallpaperStore.Kept, size: CGSize, scale: CGFloat, moving: Bool = true, fades: Bool = false, live: Bool = false) {
        drawing += 1
        let turn = drawing
        fading = fading || fades
        let moves = kept.photo == nil && kept.motion != .still && !Self.reduceMotion
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let bounds = CGRect(origin: .zero, size: size)
        root.bounds = bounds
        root.position = CGPoint(x: size.width / 2, y: size.height / 2)
        for layer in self.moving + [picture] {
            layer.frame = bounds
            layer.contentsScale = scale
            layer.mask?.frame = bounds
        }
        for layer in self.moving {
            layer.removeAnimation(forKey: "motion")
            layer.startPoint = CGPoint(x: 0.5, y: Self.top)
            layer.endPoint = CGPoint(x: 0.5, y: 1 - Self.top)
        }
        let phase = moves ? (CACurrentMediaTime() / kept.seconds).truncatingRemainder(dividingBy: 1) : 0
        let (w, h) = (max(Int(size.width * scale), 1), max(Int(size.height * scale), 1))
        let spec = kept.spec
        let light = WallpaperTexture.Light(spec)
        let reach = WallpaperTexture.reach(spec)
        let covered = moves && (spec.texture != nil || spec.curve != nil || reach > 0)
        var ramps: [(CAGradientLayer, (Double) -> ColorWallpaper.Oklch)] = [(gradient, { ColorWallpaper.color(spec, at: $0) })]
        if covered {
            ramps += zip(covers, [
                { ColorWallpaper.color(spec, at: min(max($0 + reach, 0), 1)) },
                { ColorWallpaper.color(spec, at: min(max($0 - reach, 0), 1)) },
                light.shade, light.lit, light.lit,
            ])
            // The lightboxes' three have nothing to show without one.
            if reach == 0 { ramps = [ramps[0], ramps[3], ramps[4]] }
        }
        for (layer, ramp) in ramps { layer.colors = Self.colors(kept, ramp, phase: phase, moves: moves) }
        picture.isHidden = moves
        mask(covered ? Masks(spec: spec, width: w, height: h) : nil, turn)
        waiting = nil
        if moves {
            if fading { Self.fade(root) }
            fading = false
            picture.contents = nil
            guard moving else { return }
            for (layer, ramp) in ramps {
                let animation = CAKeyframeAnimation(keyPath: "colors")
                animation.values = (0...Self.frames).map { Self.colors(kept, ramp, phase: Double($0) / Double(Self.frames), moves: true) }
                animation.duration = kept.seconds
                animation.repeatCount = .infinity
                animation.isRemovedOnCompletion = false
                animation.timeOffset = phase * kept.seconds
                layer.add(animation, forKey: "motion")
            }
            return
        }
        // The last picture stays until the next is drawn.
        guard live else { return finish(kept, w, h, turn, on: Self.queue) }
        waiting = Rough(kept: kept, width: w, height: h, turn: turn)
        sketch()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.drawing == turn else { return }
            self.finish(kept, w, h, turn, on: Self.sharpening)
        }
    }

    /// Draws a still at every pixel, unless there is a newer look by then.
    private func finish(_ kept: WallpaperStore.Kept, _ w: Int, _ h: Int, _ turn: Int, on queue: DispatchQueue) {
        queue.async { [weak self] in
            guard DispatchQueue.main.sync(execute: { self?.drawing == turn }) else { return }
            let image = Self.still(kept, width: w, height: h)
            DispatchQueue.main.async {
                guard let self, self.drawing == turn else { return }
                if self.fading { Self.fade(self.picture) }
                self.fading = false
                self.put(image, turn)
            }
        }
    }

    private func put(_ image: CGImage?, _ turn: Int) {
        shown = turn
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = image
        CATransaction.commit()
        CATransaction.flush()
    }

    /// A look to draw at fewer pixels while it changes.
    private struct Rough {
        let kept: WallpaperStore.Kept
        let width: Int
        let height: Int
        let turn: Int
    }

    /// The newest look not yet begun. Those between it and the one being drawn are never drawn.
    private var waiting: Rough?
    private var sketching = false
    /// The turn of the picture there is.
    private var shown = 0
    /// How many times fewer pixels a rough one has each way, as few as keep up.
    private var coarse = 2
    private let photos = Photos()
    private static let sharpening = DispatchQueue(label: "com.artifact.wallpaper.sharpen", qos: .userInitiated)

    /// Draws the newest look, then whichever is newest by then.
    private func sketch() {
        guard !sketching, let next = waiting else { return }
        waiting = nil
        sketching = true
        let (coarse, photos) = (coarse, photos)
        Self.queue.async { [weak self] in
            let (start, reads) = (CACurrentMediaTime(), photos.reads)
            let image = Self.still(next.kept, width: max(next.width / coarse, 1), height: max(next.height / coarse, 1), from: photos)
            let took = CACurrentMediaTime() - start
            // Reading the photo is done once, and says nothing of the next one's time.
            let read = photos.reads != reads
            DispatchQueue.main.async {
                guard let self else { return }
                self.sketching = false
                if read {} else if took > 0.03 { self.coarse = min(coarse + 1, 4) } else if took < 0.008 { self.coarse = max(coarse - 1, 1) }
                if next.turn > self.shown, !self.picture.isHidden { self.put(image, next.turn) }
                self.sketch()
            }
        }
    }

    /// The last photo read, since a changing look asks for the same one. On the drawing queue only.
    private final class Photos: @unchecked Sendable {
        private var last: (data: Data, side: Int, image: CGImage)?
        private(set) var reads = 0

        func photo(_ data: Data, covering side: Int) -> CGImage? {
            // Reading one takes longer than drawing it, so a larger one than is asked for will do.
            if let last, last.side >= side, last.data == data { return last.image }
            // A curve asks for more as it bends.
            let side = (side + 511) / 512 * 512
            last = WallpaperPicture.photo(data, covering: side).map { (data, side, $0) }
            reads += 1
            return last?.image
        }
    }

    private static func fade(_ layer: CALayer) {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 10
        layer.add(fade, forKey: "fade")
    }

    /// Draws the covers' masks where they changed. The last ones stay until then, and nil hides them all.
    private func mask(_ masks: Masks?, _ turn: Int) {
        guard masks != masked else { return }
        guard let masks else {
            masked = nil
            for layer in covers {
                layer.isHidden = true
                layer.mask?.contents = nil
            }
            return
        }
        Self.queue.async { [weak self] in
            guard DispatchQueue.main.sync(execute: { self?.drawing == turn }),
                  let drawn = WallpaperTexture.masks(masks.spec, width: masks.width, height: masks.height, unit: WallpaperPicture.unit(masks.width, masks.height)) else { return }
            let images = [drawn.below, drawn.above, drawn.shade, drawn.lit, drawn.box].map { $0.isEmpty ? nil : WallpaperPicture.mask($0, width: masks.width, height: masks.height) }
            DispatchQueue.main.async {
                guard let self, self.drawing == turn else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                for (layer, image) in zip(self.covers, images) {
                    layer.mask?.contents = image
                    layer.isHidden = image == nil
                }
                self.masked = masks
                CATransaction.commit()
                CATransaction.flush()
            }
        }
    }

    static func still(_ kept: WallpaperStore.Kept, width: Int, height: Int) -> CGImage? { still(kept, width: width, height: height, from: nil) }

    private static func still(_ kept: WallpaperStore.Kept, width: Int, height: Int, from photos: Photos?) -> CGImage? {
        let needs = WallpaperCurve.needs(kept.spec.curve, width: width, height: height)
        return WallpaperPicture.draw(kept.spec, photo: kept.photo.flatMap { data in
            // A larger photo needs more of its pixels, up to what fits in memory.
            let covers = max(needs.width, needs.height)
            let side = min(Int(Double(covers) * kept.place.zoom), max(covers, 3072))
            return photos.map { $0.photo(data, covering: side) } ?? WallpaperPicture.photo(data, covering: side)
        }, place: kept.place, dims: kept.dims, width: width, height: height)
    }

    /// The colors from top to bottom, `phase` of the way round the motion.
    /// Drift slides the gradient past its ends and back; Hue turns every color.
    private static func colors(_ kept: WallpaperStore.Kept, _ ramp: (Double) -> ColorWallpaper.Oklch, phase: Double, moves: Bool) -> [CGColor] {
        let space = CGColorSpace(name: CGColorSpace.displayP3)!
        let slide = moves && kept.motion == .drift ? 0.35 * sin(2 * .pi * phase) : 0
        let turn = moves && kept.motion == .hue ? 360 * phase : 0
        return (0...stops).map { i in
            var color = ramp(min(max(Double(i) / Double(stops) + slide, 0), 1))
            color.h = (color.h + turn).truncatingRemainder(dividingBy: 360)
            let c = ColorWallpaper.p3(color)
            return CGColor(colorSpace: space, components: [c.x, c.y, c.z, 1])!
        }
    }
}
