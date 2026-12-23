import AlchemyWallpaper
import AppKit
import ExtensionFoundation
import IOSurface
import os

// The private-API plumbing here follows Aerial's WallpaperExtension (MIT, LICENSE-Aerial).

let logger = Logger(subsystem: "com.artifact.quicksilver.wallpaper", category: "wallpaper")
func debugLog(_ s: String) { logger.notice("\(s, privacy: .public)") }

@main
final class WallpaperExtension: NSObject, AppExtension {
    override required init() {
        super.init()
        let ok = dlopen("/System/Library/PrivateFrameworks/WallpaperExtensionKit.framework/WallpaperExtensionKit", RTLD_LAZY) != nil
        debugLog("INIT pid=\(getpid()) framework=\(ok)")
        patchSnapshotEncode()
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in DispatchQueue.main.async { Hosted.reload() } },
                                        WallpaperStore.changed as CFString, nil, .deliverImmediately)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { _ in Hosted.reload() }
    }

    var configuration: some AppExtensionConfiguration { Config() }

    /// The system's encode wants exactly NSXPCCoder, and XPC hands it a subclass.
    private func patchSnapshotEncode() {
        let sel = NSSelectorFromString("encodeWithCoder:")
        guard let cls = objc_getClass("WallpaperSnapshotXPC") as? AnyClass,
              let method = class_getInstanceMethod(cls, sel), let coderClass = NSClassFromString("NSXPCCoder") else {
            return debugLog("snapshot patch: class or method missing")
        }
        typealias Encode = @convention(c) (AnyObject, Selector, NSCoder) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Encode.self)
        let block: @convention(block) (AnyObject, NSCoder) -> Void = { obj, coder in
            let was: AnyClass = object_getClass(coder)!
            object_setClass(coder, coderClass)
            original(obj, sel, coder)
            object_setClass(coder, was)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}

struct Config: AppExtensionConfiguration {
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
        return true
    }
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

    init(context: CAContext, size: CGSize, scale: CGFloat, suspended: Bool) {
        self.context = context
        self.size = size
        self.scale = scale
        self.suspended = suspended
    }

    func draw(_ kept: WallpaperStore.Kept) { drawing.show(kept, size: size, scale: scale, moving: !suspended) }

    static func reload() {
        let kept = WallpaperStore.load()
        debugLog("RELOAD \(ColorWallpaper.write(kept.spec)) \(kept.motion.rawValue) \(kept.seconds) on \(hosted.count)")
        for h in hosted.values { h.draw(kept) }
        CATransaction.flush()
    }
}

final class Handler: NSObject, WallpaperExtensionXPCProtocol {
    typealias Done = ((any Error)?) -> Void

    private func key(_ id: Any?) -> String {
        let s = (id as? NSObject).map { String(describing: Mirror(reflecting: $0).children.first?.value ?? "") } ?? ""
        return s.range(of: "[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}", options: .regularExpression).map { String(s[$0]) } ?? s
    }

    private func inner(_ request: Any?) -> Any? { (request as? NSObject).flatMap { Mirror(reflecting: $0).children.first?.value } }

    private func destination(_ request: Any?) -> (size: CGSize, scale: CGFloat, display: UInt32?) {
        var out: (CGSize, CGFloat, UInt32?) = (CGSize(width: 1512, height: 948), 2, nil)
        guard let v = inner(request), let d = Mirror(reflecting: v).children.first(where: { $0.label == "destination" })?.value else {
            debugLog("no destination in request")
            return out
        }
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

    func acquire(withId id: Any?, request: Any?, reply: @escaping (Any?, (any Error)?) -> Void) {
        DispatchQueue.main.async { [self] in
            let d = destination(request)
            debugLog("ACQUIRE \(key(id)) \(d.size) @\(d.scale) display=\(d.display ?? 0) \(state(request))")
            var options: [String: Any] = ["contentsScale": d.scale]
            if let n = d.display { options["displayId"] = n }
            guard let context = CAContext.remoteContext(withOptions: options) as? CAContext, context.contextId != 0,
                  let cls = objc_getClass("WallpaperRemoteContextXPC") as? AnyClass, let raw = class_createInstance(cls, 0) else {
                debugLog("ACQUIRE failed: no context")
                return reply(nil, NSError(domain: "QuicksilverWallpaper", code: 1))
            }
            let shown = Hosted(context: context, size: d.size, scale: d.scale, suspended: state(request).contains("activityState=suspended"))
            shown.draw(WallpaperStore.load())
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
                let d = destination(request)
                h.size = d.size
                h.scale = d.scale
                h.suspended = state(request).contains("activityState=suspended")
                h.draw(WallpaperStore.load())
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
        let shown = DispatchQueue.main.sync { hosted[key(id)].map { ($0.size, $0.scale) } } ?? (CGSize(width: 1512, height: 948), 1)
        let (w, h) = (max(Int(shown.0.width * shown.1), 1), max(Int(shown.0.height * shown.1), 1))
        guard let image = WallpaperLayer.still(WallpaperStore.load(), width: w, height: h),
              let surface = IOSurface(properties: [.width: w, .height: h, .bytesPerElement: 4, .pixelFormat: 0x4247_5241]),
              let cls = objc_getClass("WallpaperSnapshotXPC") as? AnyClass, let raw = class_createInstance(cls, 0) else { return reply(nil, NSError(domain: "QuicksilverWallpaper", code: 2)) }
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
    func invokeContextMenuAction(withMenuItemID m: Any?, groupItemID g: Any?, reply: @escaping Done) { reply(nil) }
    func isChoiceDownloaded(with c: Any?, reply: @escaping (Bool, (any Error)?) -> Void) { reply(true, nil) }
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

/// The one entry in System Settings' Wallpaper pane.
enum Picker {
    static func models() -> AnyObject? {
        let provider = ChoiceProviderID(rawValue: Bundle.main.bundleIdentifier!)
        guard let thumb = thumbnail() else { return nil }
        let id = ChoiceID(id: "quicksilver", descriptor: .init(provider: provider, identifier: "quicksilver", files: [], configuration: Data("quicksilver".utf8)))
        let choice = ChoiceDescriptor(id: id, provider: provider, identifier: "quicksilver", name: "Quicksilver", localizedDescription: "Your colors, set in Quicksilver Wallpaper",
                                      thumbnail: .image(url: thumb), isDownloaded: true, options: [])
        let item = SettingsItem(id: id, localizedName: "Quicksilver", thumbnail: .image(url: thumb), choice: choice, contentBadge: .dynamic, showInTopLevel: true, sortOrder: 0, disposability: .none)
        let group = SettingsGroup(id: .init(id: "quicksilver"), items: [item], localizedName: "Quicksilver", disposability: .none, sortOrder: -50,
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

    static func thumbnail() -> URL? {
        guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first, let image = WallpaperLayer.still(WallpaperStore.load(), width: 480, height: 300) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("quicksilver.png")
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
        do { try png.write(to: url); return url } catch { debugLog("thumbnail \(error)"); return nil }
    }
}
