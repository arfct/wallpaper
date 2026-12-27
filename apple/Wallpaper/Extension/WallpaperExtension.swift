import WallpaperKit
import AppKit
import ExtensionFoundation
import IOSurface
import os

// The private-API plumbing here follows Aerial's WallpaperExtension (MIT, LICENSE-Aerial).

let logger = Logger(subsystem: "com.artifact.wallpaper", category: "wallpaper")
func debugLog(_ s: String) { logger.notice("\(s, privacy: .public)") }

@main
final class WallpaperExtension: NSObject, AppExtension {
    override required init() {
        super.init()
        Installed.start()
        let ok = dlopen("/System/Library/PrivateFrameworks/WallpaperExtensionKit.framework/WallpaperExtensionKit", RTLD_LAZY) != nil
        debugLog("INIT pid=\(getpid()) framework=\(ok)")
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in DispatchQueue.main.async { Hosted.reload() } },
                                        WallpaperStore.changed as CFString, nil, .deliverImmediately)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { _ in Hosted.reload() }
    }

    var configuration: some AppExtensionConfiguration { Config() }
}

struct Config: AppExtensionConfiguration {
    /// WallpaperAgent's connection, to send it new tiles.
    private static weak var latest: NSXPCConnection?

    static func sendTiles() {
        guard let models = Picker.models(), let agent = latest?.remoteObjectProxyWithErrorHandler({ debugLog("TILES not sent: \($0)") }) as? any WallpaperExtensionProxyXPCProtocol else { return }
        agent.updateSettingsViewModels(models) { debugLog("TILES sent, error=\(String(describing: $0))") }
    }

    func accept(connection: NSXPCConnection) -> Bool {
        debugLog("ACCEPT from pid=\(connection.processIdentifier)")
        let exported = NSXPCInterface(with: (any WallpaperExtensionXPCProtocol).self)
        let names = ["WallpaperIDXPC", "WallpaperCreationRequestXPC", "WallpaperUpdateRequestXPC", "WallpaperRemoteContextXPC",
                     "WallpaperSnapshotXPC", "WallpaperContentTypeSetXPC", "WallpaperChoiceIDXPC", "WallpaperChoiceIDsXPC",
                     "WallpaperExtensionChoiceRequestXPC", "WallpaperChoiceRequestAdditionResultXPC", "WallpaperDebugRequestXPC",
                     "WallpaperDebugResponseXPC", "WallpaperMigrationVersionXPC", "WallpaperSettingsViewModelsXPC", "AuditTokenXPC"]
        let found = names.compactMap { objc_getClass($0) as? NSObject.Type }
        let missing = names.filter { objc_getClass($0) == nil }
        debugLog("types found=\(found.count) of \(names.count) missing=\(missing)")
        let set = NSMutableSet(array: names.compactMap { objc_getClass($0) })
        for c in [NSString.self, NSNumber.self, NSData.self, NSArray.self, NSDictionary.self, NSURL.self, NSError.self] as [AnyClass] { set.add(c) }
        let classes = Set(set.compactMap { $0 as? AnyHashable })

        typealias H = Handler
        let args: [(Selector, [(Int, Bool)])] = [
            (#selector(H.acquire(withId:request:reply:)), [(0, false), (1, false), (0, true)]),
            (#selector(H.update(withId:request:reply:)), [(0, false), (1, false)]),
            (#selector(H.invalidate(withId:reply:)), [(0, false)]),
            (#selector(H.snapshot(withId:reply:)), [(0, false), (0, true)]),
            (#selector(H.provideSettingsViewModels(withContentTypes:reply:)), [(0, false), (0, true)]),
            (#selector(H.addChoiceRequest(withChoiceRequest:onBehalfOfProcess:reply:)), [(0, false), (1, false), (0, true)]),
            (#selector(H.removeChoiceRequest(withChoiceRequest:reply:)), [(0, false)]),
            (#selector(H.selectedChoicesDidChange(for:reply:)), [(0, false)]),
            (#selector(H.invokeContextMenuAction(withMenuItemID:groupItemID:reply:)), [(0, false), (1, false)]),
            (#selector(H.isChoiceDownloaded(with:reply:)), [(0, false)]),
            (#selector(H.download(withChoiceID:reply:)), [(0, false)]),
            (#selector(H.pauseDownload(for:reply:)), [(0, false)]),
            (#selector(H.cancelDownload(for:reply:)), [(0, false)]),
            (#selector(H.resumeDownload(for:reply:)), [(0, false)]),
            (#selector(H.removeDownload(for:reply:)), [(0, false)]),
            (#selector(H.migrateSelectedChoice(for:reply:)), [(0, false), (0, true)]),
            (#selector(H.migrate(from:to:reply:)), [(0, false), (1, false)]),
            (#selector(H.skipShuffledContent(withId:reply:)), [(0, false)]),
            (#selector(H.canSkipShuffledContent(withId:reply:)), [(0, false)]),
            (#selector(H.handleDebugRequest(for:reply:)), [(0, false), (0, true)]),
            (#selector(H.handleNotification(withNamed:reply:)), [(0, false)]),
        ]
        for (sel, list) in args { for (i, ofReply) in list { exported.setClasses(classes, for: sel, argumentIndex: i, ofReply: ofReply) } }
        connection.exportedInterface = exported
        connection.remoteObjectInterface = NSXPCInterface(with: (any WallpaperExtensionProxyXPCProtocol).self)
        connection.exportedObject = Handler()
        connection.interruptionHandler = { debugLog("XPC interrupted") }
        connection.invalidationHandler = { debugLog("XPC invalidated") }
        connection.resume()
        Config.latest = connection
        return true
    }
}

/// The system's appearance, where a request doesn't give one.
enum Appearance {
    static var isDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }
}

/// The app's own copy of this extension. WallpaperAgent keeps the process
/// that is running when the app is updated, so the old one has to quit.
enum Installed {
    private static let started = date
    private static var date: Date? {
        Bundle.main.executablePath.flatMap { try? FileManager.default.attributesOfItem(atPath: $0)[.modificationDate] as? Date }
    }

    static func start() { _ = started }

    /// Whether another build is now where this one was started from.
    static var isReplaced: Bool { date.map { $0 != started } ?? false }
}

/// What is on screen, by wallpaper ID. Main queue only.
var hosted: [String: Hosted] = [:]

final class Hosted {
    let context: CAContext
    let drawing = WallpaperLayer()
    var size: CGSize
    var scale: CGFloat
    /// The display is off or covered.
    var suspended: Bool
    var dark: Bool
    let tile: PaneTile
    let values: PaneValues

    init(context: CAContext, size: CGSize, scale: CGFloat, suspended: Bool, dark: Bool, tile: PaneTile, values: PaneValues) {
        self.tile = tile
        self.values = values
        self.context = context
        self.size = size
        self.scale = scale
        self.suspended = suspended
        self.dark = dark
    }

    var kept: WallpaperStore.Kept { tile.kept(values).shown(dark: dark) }

    func draw(fades: Bool = false) { drawing.show(kept, size: size, scale: scale, moving: !suspended, fades: fades && !suspended) }

    static func reload() {
        if Installed.isReplaced {
            debugLog("REPLACED by another build, quitting")
            exit(0)
        }
        let kept = WallpaperStore.load()
        debugLog("RELOAD \(ColorWallpaper.write(kept.spec)) \(kept.motion.rawValue) \(kept.seconds) on \(hosted.count)")
        for h in hosted.values { h.draw() }
        CATransaction.flush()
        Config.sendTiles()
    }
}

final class Handler: NSObject, WallpaperExtensionXPCProtocol {
    typealias Done = ((any Error)?) -> Void

    private func key(_ id: Any?) -> String {
        let s = (id as? NSObject).map { String(describing: Mirror(reflecting: $0).children.first?.value ?? "") } ?? ""
        return s.range(of: "[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}", options: .regularExpression).map { String(s[$0]) } ?? s
    }

    private func inner(_ request: Any?) -> Any? { (request as? NSObject).flatMap { Mirror(reflecting: $0).children.first?.value } }

    /// Nil when the request has none, as an update's usually hasn't.
    private func destination(_ request: Any?) -> (size: CGSize, scale: CGFloat, display: UInt32?)? {
        var out: (CGSize, CGFloat, UInt32?) = (CGSize(width: 1512, height: 948), 2, nil)
        guard let v = inner(request), let d = Mirror(reflecting: v).children.first(where: { $0.label == "destination" })?.value else { return nil }
        for p in Mirror(reflecting: d).children {
            switch p.label {
            case "size": if let s = p.value as? CGSize { out.0 = s }
            case "scaleFactor": if let s = p.value as? CGFloat { out.1 = s }
            case "directDisplayID": if let s = p.value as? UInt32 { out.2 = s }
            default: break
            }
        }
        return out
    }

    private func state(_ request: Any?) -> String {
        let s = inner(request).map { String(describing: $0) } ?? ""
        return ["presentationMode", "activityState", "systemAppearance", "isPreview"].map { name in
            guard let r = s.range(of: name + ": ") else { return name + "=?" }
            return name + "=" + s[r.upperBound...].prefix { $0 != "," && $0 != ")" }
        }.joined(separator: " ")
    }

    private func dark(_ request: Any?) -> Bool {
        let appearance = state(request).split(separator: " ").first { $0.hasPrefix("systemAppearance=") }?.lowercased() ?? ""
        return appearance.contains("dark") ? true : appearance.contains("light") ? false : Appearance.isDark
    }

    func acquire(withId id: Any?, request: Any?, reply: @escaping (Any?, (any Error)?) -> Void) {
        DispatchQueue.main.async { [self] in
            let d = destination(request) ?? (CGSize(width: 1512, height: 948), 2, nil)
            debugLog("ACQUIRE \(key(id)) \(d.size) @\(d.scale) display=\(d.display ?? 0) \(state(request))")
            var options: [String: Any] = ["contentsScale": d.scale]
            if let n = d.display { options["displayId"] = n }
            guard let context = CAContext.remoteContext(withOptions: options) as? CAContext, context.contextId != 0,
                  let cls = objc_getClass("WallpaperRemoteContextXPC") as? AnyClass, let raw = class_createInstance(cls, 0) else {
                debugLog("ACQUIRE failed: no context")
                return reply(nil, NSError(domain: "ArtifactWallpaper", code: 1))
            }
            let descriptor = inner(request).flatMap { Mirror(reflecting: $0).children.first { $0.label == "descriptor" }?.value }
            let (tile, values) = PaneValues.read(descriptor)
            debugLog("TILE \(tile.id) values=\(values.values.keys.sorted()) motion=\(values.motion?.rawValue ?? "-") seconds=\(values.seconds ?? 0)")
            if tile == .custom, !state(request).contains("isPreview=true") { debugLog("pane saved=\(values.saveCustom())") }
            let shown = Hosted(context: context, size: d.size, scale: d.scale, suspended: state(request).contains("activityState=suspended"), dark: dark(request), tile: tile, values: values)
            shown.draw()
            context.layer = shown.drawing.root
            CATransaction.flush()
            hosted[key(id)] = shown
            let box = raw as AnyObject
            let offset = class_getInstanceVariable(cls, "box").map(ivar_getOffset) ?? 8
            Unmanaged.passUnretained(box).toOpaque().advanced(by: offset).storeBytes(of: context.contextId, as: UInt32.self)
            reply(box, nil)
            debugLog("ACQUIRE replied context=\(context.contextId)")
        }
    }

    func update(withId id: Any?, request: Any?, reply: @escaping Done) {
        DispatchQueue.main.async { [self] in
            debugLog("UPDATE \(key(id)) \(state(request))")
            if let h = hosted[key(id)] {
                if let d = destination(request) { (h.size, h.scale) = (d.size, d.scale) }
                h.suspended = state(request).contains("activityState=suspended")
                let was = h.dark
                h.dark = dark(request)
                if h.dark != was { debugLog("APPEARANCE dark=\(h.dark) \(h.tile.id)") }
                h.draw(fades: h.dark != was)
                CATransaction.flush()
            }
            reply(nil)
        }
    }

    func invalidate(withId id: Any?, reply: @escaping Done) {
        DispatchQueue.main.async { [self] in
            debugLog("INVALIDATE \(key(id))")
            hosted[key(id)] = nil
            reply(nil)
        }
    }

    func snapshot(withId id: Any?, reply: @escaping (Any?, (any Error)?) -> Void) {
        debugLog("SNAPSHOT \(key(id))")
        let shown = DispatchQueue.main.sync { hosted[key(id)].map { ($0.size, $0.scale, $0.kept) } } ?? (CGSize(width: 1512, height: 948), 1, WallpaperStore.load().shown(dark: Appearance.isDark))
        let (w, h) = (max(Int(shown.0.width * shown.1), 1), max(Int(shown.0.height * shown.1), 1))
        guard let image = WallpaperLayer.still(shown.2, width: w, height: h),
              let surface = IOSurface(properties: [.width: w, .height: h, .bytesPerElement: 4, .pixelFormat: 0x4247_5241]),
              let cls = objc_getClass("WallpaperSnapshotXPC") as? AnyClass, let raw = class_createInstance(cls, 0) else { return reply(nil, NSError(domain: "ArtifactWallpaper", code: 2)) }
        surface.lock(options: [], seed: nil)
        CGContext(data: surface.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: surface.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        surface.unlock(options: [], seed: nil)
        let box = raw as AnyObject
        Unmanaged.passUnretained(box).toOpaque().advanced(by: 8).storeBytes(of: Unmanaged.passRetained(surface).toOpaque(), as: UnsafeRawPointer.self)
        reply(box, nil)
    }

    func provideSettingsViewModels(withContentTypes types: Any?, reply: @escaping (Any?, (any Error)?) -> Void) {
        let models = Picker.models()
        debugLog("SETTINGS asked, replied=\(models != nil)")
        reply(models, nil)
    }

    func addChoiceRequest(withChoiceRequest r: Any?, onBehalfOfProcess p: Any?, reply: @escaping (Any?, (any Error)?) -> Void) { reply(nil, nil) }
    func removeChoiceRequest(withChoiceRequest r: Any?, reply: @escaping Done) { reply(nil) }
    func selectedChoicesDidChange(for id: Any?, reply: @escaping Done) { debugLog("SELECTED changed"); reply(nil) }
    /// The tile's Customize… opens the app, which this extension is inside: App.app/Contents/Extensions/This.appex.
    func invokeContextMenuAction(withMenuItemID m: Any?, groupItemID g: Any?, reply: @escaping Done) {
        debugLog("MENU \(String(describing: m)) on \(String(describing: g))")
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        NSWorkspace.shared.openApplication(at: app, configuration: .init()) { _, error in
            debugLog("MENU opened \(app.lastPathComponent), error=\(String(describing: error))")
            reply(error)
        }
    }
    func isChoiceDownloaded(with c: Any?, reply: @escaping (NSNumber?, (any Error)?) -> Void) { reply(true, nil) }
    func download(withChoiceID c: Any?, reply: @escaping Done) -> Any? { reply(nil); return nil }
    func pauseDownload(for c: Any?, reply: @escaping Done) { reply(nil) }
    func cancelDownload(for c: Any?, reply: @escaping Done) { reply(nil) }
    func resumeDownload(for c: Any?, reply: @escaping Done) { reply(nil) }
    func removeDownload(for c: Any?, reply: @escaping Done) { reply(nil) }
    func migrateSelectedChoice(for id: Any?, reply: @escaping (Any?, (any Error)?) -> Void) { reply(nil, nil) }
    func migrate(from a: Any?, to b: Any?, reply: @escaping Done) { reply(nil) }
    func skipShuffledContent(withId id: Any?, reply: @escaping Done) { reply(nil) }
    func canSkipShuffledContent(withId id: Any?, reply: @escaping (Bool, (any Error)?) -> Void) { reply(false, nil) }
    func handleDebugRequest(for r: Any?, reply: @escaping (Any?, (any Error)?) -> Void) { reply(nil, nil) }
    func handleNotification(withNamed n: Any?, reply: @escaping Done) { debugLog("NOTIFICATION \(String(describing: n))"); reply(nil) }
}

/// The row of tiles in System Settings' Wallpaper pane.
enum Picker {
    static func models() -> AnyObject? {
        let provider = ChoiceProviderID(rawValue: Bundle.main.bundleIdentifier!)
        let items = PaneTile.all.enumerated().compactMap { order, tile -> SettingsItem? in
            let kept = tile.kept(.init())
            guard let thumb = thumbnail(tile, kept) else { return nil }
            let id = ChoiceID(id: tile.id, descriptor: .init(provider: provider, identifier: tile.id, files: [], configuration: Data(tile.id.utf8)))
            let choice = ChoiceDescriptor(id: id, provider: provider, identifier: tile.id, name: tile.name, localizedDescription: tile.name,
                                          thumbnail: .image(url: thumb), isDownloaded: true, options: tile.options(kept))
            return SettingsItem(id: id, localizedName: tile.name, thumbnail: .image(url: thumb), choice: choice, contentBadge: .dynamic, showInTopLevel: true, sortOrder: order, disposability: .none,
                                contextMenu: tile == .custom ? .init(items: [.init(id: .init(id: "customize"), localizedTitle: "Customize…")]) : nil)
        }
        guard !items.isEmpty else { return nil }
        let group = SettingsGroup(id: .init(id: "artifact"), items: items, localizedName: "Artifact Wallpaper", disposability: .none, sortOrder: -50,
                                  sortID: .init(id: "com.apple.wallpaper.aerials"), allChoiceID: nil, shouldHideItemLabels: false, contextMenu: nil, thumbnail: nil)
        let model = SettingsViewModel(groups: [group], refreshPolicy: .default, isModificationDisabled: false)
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: ShimViewModelsXPC(value: .init(desktop: model, screenSaver: model)), requiringSecureCoding: false),
              let real = objc_getClass("WallpaperSettingsViewModelsXPC") as? AnyClass, let un = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        un.requiresSecureCoding = false
        un.decodingFailurePolicy = .setErrorAndReturn
        un.setClass(real, forClassName: "ShimViewModelsXPC")
        let out = un.decodeObject(forKey: NSKeyedArchiveRootObjectKey)
        if let e = un.error { debugLog("SETTINGS decode error \(e)") }
        return out as AnyObject?
    }

    /// Named for what it shows, so the pane never keeps an old picture.
    private static func thumbnail(_ tile: PaneTile, _ kept: WallpaperStore.Kept) -> URL? {
        guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        var hash: UInt64 = 5381
        for byte in ColorWallpaper.write(kept.spec).utf8 { hash = hash &* 33 &+ UInt64(byte) }
        for byte in kept.photo ?? Data() { hash = hash &* 33 &+ UInt64(byte) }
        let url = dir.appendingPathComponent("\(tile.id)-\(String(hash, radix: 16)).png")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for old in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) where old.lastPathComponent.hasPrefix(tile.id + "-") { try? FileManager.default.removeItem(at: old) }
            guard let image = WallpaperLayer.still(kept, width: 480, height: 300) else { return nil }
            try WallpaperPicture.write(image, to: url)
            return url
        } catch { debugLog("thumbnail \(error)"); return nil }
    }
}
