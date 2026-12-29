import os

/// Stops a drawing part way, for one that a newer has overtaken. What is
/// drawn under `during` looks at it between rows and leaves the rest of the
/// picture unfinished, so whoever stops it drops what comes back.
public final class WallpaperStop: Sendable {
    private let stopped = OSAllocatedUnfairLock(initialState: false)
    @TaskLocal static var current: WallpaperStop?

    public init() {}

    public var isStopped: Bool { stopped.withLock { $0 } }
    public func stop() { stopped.withLock { $0 = true } }

    public func during<T>(_ draw: () -> T) -> T { Self.$current.withValue(self, operation: draw) }
}
