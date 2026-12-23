#if (DEBUG || LOOM_BENCH) && os(macOS)
import AppKit
import ObjectiveC

public final class CommitTrace {
    public static let shared = CommitTrace()
    public let enabled = ProcessInfo.processInfo.environment["LOOM_COMMIT_TRACE"] != nil
    private var opener: [String]?
    private var entries: [String] = []
    private var start = 0.0
    private var origin = 0.0
    private var installed = false
    var isOutside: () -> Bool = { false }

    public func beginRun() { origin = CACurrentMediaTime() }
    public func beginFrame() {
        entries = []
        start = CACurrentMediaTime()
    }

    public func endFrame(_ name: String, _ frame: Int, _ commits: Double) {
        guard enabled, commits > 1 else { return }
        var text = "=== \(name) frame \(frame) commits \(Int(commits)) at \(String(format: "%.3f", start - origin)) s\n"
        for entry in entries { text += entry + "\n" }
        FileHandle.standardError.write(Data(text.utf8))
    }

    private func stack(_ skip: Int) -> [String] { Array(Thread.callStackSymbols.dropFirst(skip).prefix(34)) }

    func touch(_ name: String) {
        guard enabled, opener == nil, Thread.isMainThread, isOutside() else { return }
        opener = [name] + stack(2)
    }

    func note(_ kind: String, counted: Bool, implicit: Bool) {
        guard enabled else { return }
        let time = String(format: "%.2f", (CACurrentMediaTime() - start) * 1000)
        if counted {
            let lines = implicit ? (opener ?? ["opener unknown"]) : stack(2)
            entries.append("-- \(kind) at \(time) ms\n" + lines.joined(separator: "\n"))
        } else if !implicit {
            entries.append("-- \(kind) at \(time) ms, not counted")
        }
        if implicit { opener = nil }
    }

    func install() {
        guard enabled, !installed else { return }
        installed = true
        for name in ["setNeedsDisplay", "setNeedsLayout", "removeFromSuperlayer", "removeAllAnimations"] { hook0(name) }
        for name in ["setContents:", "setMask:", "setSublayers:", "addSublayer:", "setBackgroundColor:", "setFilters:", "setBackgroundFilters:", "removeAnimationForKey:", "setPath:"] { hookObject(name) }
        for name in ["setHidden:", "setMasksToBounds:"] { hookBool(name) }
        for name in ["setCornerRadius:", "setZPosition:", "setContentsScale:"] { hookDouble(name) }
        for name in ["setPosition:", "setAnchorPoint:"] { hookPoint(name) }
        for name in ["setBounds:", "setFrame:", "setContentsRect:"] { hookRect(name) }
        hookFloat("setOpacity:")
        hookTransform("setTransform:")
        hookTransform("setSublayerTransform:")
        hookAnimation()
        hookValue()
        hookFlush()
    }

    private func method(_ name: String) -> Method? { class_getInstanceMethod(CALayer.self, NSSelectorFromString(name)) }

    private func hook0(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer) -> Void = { this in CommitTrace.shared.touch(name); old(this, selector) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookObject(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, UnsafeRawPointer?) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, UnsafeRawPointer?) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookBool(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, Bool) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, Bool) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookFloat(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, Float) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, Float) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookDouble(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, CGFloat) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, CGFloat) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookPoint(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, CGPoint) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, CGPoint) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookRect(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, CGRect) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, CGRect) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookTransform(_ name: String) {
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, CATransform3D) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, CATransform3D) -> Void = { this, value in CommitTrace.shared.touch(name); old(this, selector, value) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookAnimation() {
        let name = "addAnimation:forKey:"
        guard let method = method(name) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, UnsafeRawPointer?, UnsafeRawPointer?) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, UnsafeRawPointer?, UnsafeRawPointer?) -> Void = { this, value, key in CommitTrace.shared.touch(name); old(this, selector, value, key) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookValue() {
        let name = "setValue:forKey:"
        guard let method = class_getClassMethod(CATransaction.self, NSSelectorFromString(name)) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector, UnsafeRawPointer?, UnsafeRawPointer?) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString(name)
        let block: @convention(block) (UnsafeRawPointer, UnsafeRawPointer?, UnsafeRawPointer?) -> Void = { this, value, key in CommitTrace.shared.touch("CATransaction " + name); old(this, selector, value, key) }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hookFlush() {
        guard let method = class_getClassMethod(CATransaction.self, NSSelectorFromString("flush")) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString("flush")
        let block: @convention(block) (UnsafeRawPointer) -> Void = { this in
            if Thread.isMainThread { CommitTrace.shared.note("flush", counted: false, implicit: false) }
            old(this, selector)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}
#endif
