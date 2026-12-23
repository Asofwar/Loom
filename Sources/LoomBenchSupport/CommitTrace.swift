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
        fired = []
        appKit = [:]
        flushed = false
        seen = nil
        blocks = []
        allocations = nil
        if enabled { AllocationTrace.stop() }
        start = CACurrentMediaTime()
    }

    public func endFrame(_ name: String, _ frame: Int, _ commits: Double) {
        guard enabled else { return }
        AllocationTrace.stop()
        guard commits > 1 else { return }
        var text = "=== \(name) frame \(frame) commits \(Int(commits)) at \(String(format: "%.3f", start - origin)) s\n"
        for entry in entries { text += entry + "\n" }
        for site in Set(fired) { text += "-- completion at 0 ms\n" + site + "\n" }
        let now = CACurrentMediaTime()
        var ended: [String: Int] = [:]
        for item in added where item.end > start - 0.03 && item.end < now + 0.002 {
            let lines = item.stack.dropFirst(3).prefix(14).map { AllocationTrace.describe($0.uintValue) }
            ended["-- ended " + item.label + " at 0 ms\n" + lines.joined(separator: "\n") + "\n", default: 0] += 1
        }
        for (entry, _) in ended.sorted(by: { $0.value > $1.value }).prefix(12) { text += entry }
        let end = allocations ?? AllocationTrace.count
        for group in AllocationTrace.report(from: 0, to: end).prefix(40) where !group.lines.contains(where: { $0.contains("CommitMeter") || $0.contains("CommitTrace") }) { text += "-- quartz at 0 ms\n" + group.lines.joined(separator: "\n") + "\n" }
        let callouts = AllocationTrace.callouts(from: 0, to: end).sorted { $0.value > $1.value }.prefix(8)
        if !callouts.isEmpty { text += "-- callouts at 0 ms\n" + callouts.map { $0.key }.joined(separator: "\n") + "\n" }
        if !AllocationTrace.available { text += "-- quartz unavailable at 0 ms\nno logger\n" }
        if !blocks.isEmpty { text += "-- blocks at 0 ms\n" + blocks.joined(separator: "\n") + "\n" }
        for (name, lines) in appKit.sorted(by: { $0.key < $1.key }) { text += "-- appkit " + name + " at 0 ms\n" + lines.joined(separator: "\n") + "\n" }
        FileHandle.standardError.write(Data(text.utf8))
    }

    private func stack(_ skip: Int) -> [String] { Array(Thread.callStackSymbols.dropFirst(skip).prefix(34)) }

    var muted = false
    private var flushed = false
    private var appKit: [String: [String]] = [:]
    private var seen: String?
    private var blocks: [String] = []
    private var allocations: Int?
    private struct Added {
        let at: Double
        let end: Double
        let label: String
        let stack: [NSNumber]
    }
    private var added: [Added] = []

    func adding(_ animation: CAAnimation?, _ key: String?) {
        guard enabled, !muted, Thread.isMainThread, isRecording(), let animation, key != "probe" else { return }
        let now = CACurrentMediaTime()
        let begin = animation.beginTime > 0 ? animation.beginTime : now
        let speed = animation.speed > 0 ? Double(animation.speed) : 1
        let repeats = Double(max(1, animation.repeatCount)) * (animation.autoreverses ? 2 : 1)
        let label = "\(type(of: animation)) key \(key ?? "nil") path \((animation as? CAPropertyAnimation)?.keyPath ?? "-") duration \(String(format: "%.3f", animation.duration)) removes \(animation.isRemovedOnCompletion) delegate \(animation.delegate.map { String(describing: type(of: $0)) } ?? "none")"
        added.removeAll { $0.end < now - 1 }
        added.append(Added(at: now, end: begin + animation.duration * repeats / speed, label: label, stack: Thread.callStackReturnAddresses))
    }

    public func ranBlock(_ file: String, _ line: UInt) {
        guard enabled, !muted, flushed, isRecording() else { return }
        let place = "\(file):\(line)"
        if blocks.count < 40 { blocks.append(place) }
        check("block " + place)
    }

    func verified(_ name: String) {
        guard enabled, !muted, flushed, seen == nil, opener == nil, Thread.isMainThread, isOutside() else { return }
        muted = true
        let open = CommitMeter.shared.isImplicitOpen()
        muted = false
        if open {
            seen = name
            opener = [name] + stack(2)
        }
    }

    func touch(_ name: String) {
        guard enabled, !muted, opener == nil, Thread.isMainThread, isOutside() else { return }
        opener = [name] + stack(2)
    }

    func appKitTouch(_ name: String) {
        guard enabled, !muted, Thread.isMainThread, isRecording() else { return }
        let key = name + (flushed ? " after flush" : " in frame")
        if appKit[key] == nil, appKit.count < 12 { appKit[key] = stack(2) }
    }

    var isRecording: () -> Bool = { false }

    func ranQueueBlock(_ kind: String, _ frames: [UnsafeMutableRawPointer], _ entry: UnsafeMutableRawPointer?) {
        guard enabled, !muted, flushed, isRecording() else { return }
        let name = kind + " " + (entry.map { AllocationTrace.describe(UInt(bitPattern: $0)) } ?? "?")
        if blocks.count < 40 { blocks.append(name) }
        let known = seen != nil
        check("queue block")
        if !known, seen != nil, opener == nil {
            opener = [name, "SCHEDULED BY"] + frames.dropFirst(2).map { AllocationTrace.describe(UInt(bitPattern: $0)) }
        }
    }

    private func connectQueueProbe() {
        typealias Report = @convention(c) (UnsafePointer<CChar>, UnsafePointer<UnsafeMutableRawPointer?>, Int32, UnsafeMutableRawPointer?) -> Void
        typealias Connect = @convention(c) (Report?) -> Void
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "queue_probe_report") else {
            FileHandle.standardError.write(Data("### QUEUE PROBE missing\n".utf8))
            return
        }
        unsafeBitCast(symbol, to: Connect.self)({ kind, frames, count, entry in
            CommitTrace.shared.ranQueueBlock(String(cString: kind), (0..<Int(count)).compactMap { frames[$0] }, entry)
        })
        FileHandle.standardError.write(Data("### QUEUE PROBE connected\n".utf8))
    }

    private func check(_ place: String) {
        guard enabled, flushed, seen == nil, isOutside() else { return }
        muted = true
        AllocationTrace.pause(true)
        let open = CommitMeter.shared.isImplicitOpen()
        AllocationTrace.pause(false)
        muted = false
        if open {
            seen = place
            allocations = AllocationTrace.count
        }
    }

    func note(_ kind: String, counted: Bool, implicit: Bool) {
        guard enabled else { return }
        let time = String(format: "%.2f", (CACurrentMediaTime() - start) * 1000)
        if counted {
            let lines = implicit ? (opener ?? ["opener unknown"]) : stack(2)
            let place = implicit && flushed ? ", first seen open at " + (seen ?? "count") : ""
            entries.append("-- \(kind)\(place) at \(time) ms\n" + lines.joined(separator: "\n"))
        } else if !implicit {
            entries.append("-- \(kind) at \(time) ms, not counted")
        }
        if implicit {
            opener = nil
            seen = nil
        }
    }

    func install() {
        guard enabled, !installed else { return }
        installed = true
        connectQueueProbe()
        for name in ["CALayer", "CAShapeLayer", "CAGradientLayer", "CATextLayer", "CAMetalLayer", "CAReplicatorLayer", "CATransformLayer", "CABackdropLayer", "CATiledLayer"] {
            guard let type = NSClassFromString(name) else { continue }
            hookAll(type, label: name) { CommitTrace.shared.touch($0) }
        }
        hookAll(object_getClass(CATransaction.self)!, label: "CATransaction", skip: ["begin", "commit", "meteredBegin", "meteredCommit", "flush", "lock", "unlock"]) { CommitTrace.shared.touch($0) }
        hookAll(NSView.self, label: "NSView", only: ["setNeedsDisplay:", "setNeedsDisplayInRect:", "setNeedsLayout:", "setNeedsUpdateConstraints:", "addSubview:", "addSubview:positioned:relativeTo:", "removeFromSuperview", "setFrame:", "setFrameSize:", "setFrameOrigin:", "setHidden:", "addTrackingArea:", "removeTrackingArea:", "updateTrackingAreas", "invalidateIntrinsicContentSize", "updateLayer", "layout", "displayIfNeeded", "setLayer:", "setWantsLayer:", "setToolTip:", "discardCursorRects", "setAlphaValue:"]) { CommitTrace.shared.appKitTouch($0) }
        hookAll(NSWindow.self, label: "NSWindow", only: ["displayIfNeeded", "layoutIfNeeded", "setViewsNeedDisplay:", "invalidateCursorRectsForView:", "resetCursorRects", "updateConstraintsIfNeeded", "display", "invalidateShadow", "makeFirstResponder:"]) { CommitTrace.shared.appKitTouch($0) }
        hookFlush()
        hookAdding()
        hookCompletion()
        for name in ["presentationLayer", "modelLayer", "animationKeys", "animationForKey:", "layoutIfNeeded", "displayIfNeeded", "layoutSublayers", "display", "dealloc", "layoutManager", "actionForKey:"] { hookVerified(CALayer.self, name) }
        if let type = NSClassFromString("LoomCoreAnimationCA.LoomAnimationCompletion") { hookVerified(type, "animationDidStop:finished:") }
        let activities: [(CFRunLoopActivity, String)] = [(.beforeTimers, "beforeTimers"), (.beforeSources, "beforeSources"), (.beforeWaiting, "beforeWaiting"), (.afterWaiting, "afterWaiting"), (.exit, "exit")]
        for (activity, name) in activities {
            for order in [-3_000_000, -1, 1_000_000, 1_990_000, 1_999_998] {
                let observer = CFRunLoopObserverCreateWithHandler(nil, activity.rawValue, true, order, { _, _ in CommitTrace.shared.check("\(name) order \(order)") })
                CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            }
        }
        if ProcessInfo.processInfo.environment["LOOM_COMMIT_OBSERVERS"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                FileHandle.standardError.write(Data(("### RUNLOOP\n" + String(describing: CFCopyDescription(CFRunLoopGetMain())) + "\n### END\n").utf8))
            }
        }
    }

    private func hookAll(_ type: AnyClass, label: String, only: [String]? = nil, skip: [String] = [], _ action: @escaping (String) -> Void) {
        var count: UInt32 = 0
        guard let methods = class_copyMethodList(type, &count) else { return }
        defer { free(methods) }
        let prefixes = ["set", "insert", "add", "remove", "replace", "_set", "invalidate", "scroll", "resize"]
        for index in 0..<Int(count) {
            let method = methods[index], name = NSStringFromSelector(method_getName(method))
            if let only { guard only.contains(name) else { continue } } else {
                guard !skip.contains(name), prefixes.contains(where: name.hasPrefix) else { continue }
            }
            hook(method, label + " " + name, action)
        }
    }

    private func hookAdding() {
        let selector = NSSelectorFromString("addAnimation:forKey:")
        guard let method = class_getInstanceMethod(CALayer.self, selector) else { return }
        typealias F = @convention(c) (UInt, Selector, CAAnimation?, NSString?) -> Void
        let call = unsafeBitCast(method_getImplementation(method), to: F.self)
        let block: @convention(block) (UInt, CAAnimation?, NSString?) -> Void = { this, animation, key in
            CommitTrace.shared.adding(animation, key as String?)
            call(this, selector, animation, key)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private var fired: [String] = []

    private func hookCompletion() {
        let selector = NSSelectorFromString("setCompletionBlock:")
        guard let method = class_getClassMethod(CATransaction.self, selector) else { return }
        typealias F = @convention(c) (AnyClass, Selector, (@convention(block) () -> Void)?) -> Void
        let call = unsafeBitCast(method_getImplementation(method), to: F.self)
        let block: @convention(block) (AnyClass, (@convention(block) () -> Void)?) -> Void = { type, work in
            guard let work, !CommitTrace.shared.muted, CommitTrace.shared.isRecording() else { return call(type, selector, work) }
            let site = Thread.callStackReturnAddresses
            let wrapped: @convention(block) () -> Void = {
                CommitTrace.shared.completed(site)
                work()
            }
            call(type, selector, wrapped)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func completed(_ site: [NSNumber]) {
        guard isRecording(), fired.count < 20 else { return }
        fired.append(site.dropFirst(2).prefix(16).map { AllocationTrace.describe($0.uintValue) }.joined(separator: "\n"))
    }

    private func hookVerified(_ type: AnyClass, _ name: String) {
        guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { return }
        typealias F = @convention(c) (UInt, Selector, UInt, UInt) -> UInt
        let call = unsafeBitCast(method_getImplementation(method), to: F.self), selector = method_getName(method)
        let block: @convention(block) (UInt, UInt, UInt) -> UInt = { this, a, b in
            let result = call(this, selector, a, b)
            CommitTrace.shared.verified("after " + name)
            return result
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    private func hook(_ method: Method, _ name: String, _ action: @escaping (String) -> Void) {
        let result = method_copyReturnType(method)
        defer { free(result) }
        guard String(cString: result) == "v" || String(cString: result) == "Vv" else { return }
        var words = 0, shape = ""
        for index in 2..<max(2, method_getNumberOfArguments(method)) {
            guard let raw = method_copyArgumentType(method, index) else { return }
            defer { free(raw) }
            let type = String(cString: raw).drop { "rnNoORV".contains($0) }
            if type.hasPrefix("{CGPoint") || type.hasPrefix("{CGSize") { shape += "p" }
            else if type.hasPrefix("{CGRect") { shape += "r" }
            else if type.hasPrefix("{CATransform3D") || type.hasPrefix("{CGAffineTransform") { words += 1 }
            else if type.hasPrefix("{") || type.hasPrefix("(") { return }
            else if type == "d" || type == "f" { shape += "d" }
            else { words += 1 }
        }
        let selector = method_getName(method), old = method_getImplementation(method)
        guard words <= 3 else { return }
        switch shape {
        case "":
            typealias F = @convention(c) (UInt, Selector, UInt, UInt, UInt) -> Void
            let call = unsafeBitCast(old, to: F.self)
            let block: @convention(block) (UInt, UInt, UInt, UInt) -> Void = { this, a, b, c in action(name); call(this, selector, a, b, c) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        case "d":
            typealias F = @convention(c) (UInt, Selector, UInt, UInt, UInt, Double) -> Void
            let call = unsafeBitCast(old, to: F.self)
            let block: @convention(block) (UInt, UInt, UInt, UInt, Double) -> Void = { this, a, b, c, x in action(name); call(this, selector, a, b, c, x) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        case "p":
            typealias F = @convention(c) (UInt, Selector, UInt, UInt, UInt, Double, Double) -> Void
            let call = unsafeBitCast(old, to: F.self)
            let block: @convention(block) (UInt, UInt, UInt, UInt, Double, Double) -> Void = { this, a, b, c, x, y in action(name); call(this, selector, a, b, c, x, y) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        case "r":
            typealias F = @convention(c) (UInt, Selector, UInt, UInt, UInt, Double, Double, Double, Double) -> Void
            let call = unsafeBitCast(old, to: F.self)
            let block: @convention(block) (UInt, UInt, UInt, UInt, Double, Double, Double, Double) -> Void = { this, a, b, c, x, y, w, h in action(name); call(this, selector, a, b, c, x, y, w, h) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        default: return
        }
    }

    private func hookFlush() {
        guard let method = class_getClassMethod(CATransaction.self, NSSelectorFromString("flush")) else { return }
        typealias F = @convention(c) (UnsafeRawPointer, Selector) -> Void
        let old = unsafeBitCast(method_getImplementation(method), to: F.self), selector = NSSelectorFromString("flush")
        let block: @convention(block) (UnsafeRawPointer) -> Void = { this in
            if Thread.isMainThread { CommitTrace.shared.note("flush", counted: false, implicit: false) }
            old(this, selector)
            if Thread.isMainThread, CommitTrace.shared.isRecording() {
                CommitTrace.shared.flushed = true
                AllocationTrace.start()
            }
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}
#endif
