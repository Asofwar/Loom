import AppKit
import LoomCore

package struct LoomSlide {
    package let direction: CGPoint
    package let fade: Bool

    package init?(_ name: Substring) {
        var base = name
        var fade = false
        if base.hasSuffix("Fade") {
            base = base.dropLast(4)
            fade = true
        }
        switch base {
        case "slideRight": direction = CGPoint(x: 1, y: 0)
        case "slideLeft": direction = CGPoint(x: -1, y: 0)
        case "slideBottom": direction = CGPoint(x: 0, y: 1)
        case "slideTop": direction = CGPoint(x: 0, y: -1)
        default: return nil
        }
        self.fade = fade
    }

    package func offset(distance: CGFloat?, size: CGSize, flipped: Bool) -> CGPoint {
        let along = direction.x != 0 ? size.width : size.height
        let length = max(0, distance ?? along)
        return CGPoint(x: direction.x * length, y: direction.y * length * (flipped ? 1 : -1))
    }

    package static func fadeTiming(spring: Bool, timing: CAMediaTimingFunction) -> CAMediaTimingFunction {
        spring ? CAMediaTimingFunction(name: .easeOut) : timing
    }

    package static func position(from: CGPoint, to: CGPoint, spring: Bool, duration: Double, timing: CAMediaTimingFunction) -> CABasicAnimation {
        let a: CABasicAnimation
        if spring {
            let s = CASpringAnimation(keyPath: "position")
            s.mass = 3
            s.stiffness = 1000
            s.damping = 500
            s.duration = 0.5
            s.timingFunction = CAMediaTimingFunction(name: .linear)
            s.speed = Float(0.5 / max(0.001, duration))
            a = s
        } else {
            a = CABasicAnimation(keyPath: "position")
            a.duration = duration
            a.timingFunction = timing
        }
        a.isAdditive = true
        a.fromValue = NSValue(point: from)
        a.toValue = NSValue(point: to)
        return a
    }
}

package struct LoomNativeMotion {
    private let enter: LoomTransition.Side
    package let exit: LoomTransition.Side?
    private let owner: Element

    private init(_ owner: Element) {
        self.owner = owner
        let transition = LoomTransition(owner.style.transition)
        enter = transition.enter
        exit = transition.exit
    }

    package var duration: Double { LoomSideMotion.duration(owner.style.animation) }

    package var curve: LoomCurve? {
        let duration = owner.style.animation
        guard duration > 0 else { return nil }
        return owner.style.animationCurve ?? LoomCurve(kind: .timing("easeInOut"), duration: duration, delay: 0)
    }

    package func move(_ view: NSView, to frame: CGRect) {
        Self.animate(view, to: frame, duration: duration, timing: LoomCurve.timingFunction(LoomSideMotion.timing(ofView: owner.style.animationCurve)))
    }

    private func motion(_ side: LoomTransition.Side) -> (duration: Double, timing: CAMediaTimingFunction) {
        let motion = LoomSideMotion(side, animation: owner.style.animation, curve: owner.style.animationCurve)
        return (motion.duration, LoomCurve.timingFunction(motion.timing))
    }

    package static func owner(_ e: Element) -> LoomNativeMotion? {
        var current: Element? = e
        while let x = current {
            let transition = x.style.transition
            if !transition.isEmpty && transition.contains("|") { return LoomNativeMotion(x) }
            current = x.parent
        }
        return nil
    }

    private static func scaled(_ scale: CGFloat, in layer: CALayer, pivot: CGPoint? = nil) -> CATransform3D {
        let size = layer.bounds.size
        let cx = pivot.map { $0.x - size.width * layer.anchorPoint.x } ?? size.width * (0.5 - layer.anchorPoint.x)
        let cy = pivot.map { $0.y - size.height * layer.anchorPoint.y } ?? size.height * (0.5 - layer.anchorPoint.y)
        return CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(cx, cy, 0), scale, scale, 1), -cx, -cy, 0)
    }

    private func transform(from: CATransform3D, to: CATransform3D, spring: Bool, duration: Double, timing: CAMediaTimingFunction) -> CABasicAnimation {
        let a: CABasicAnimation
        if spring {
            let s = CASpringAnimation(keyPath: "transform")
            s.mass = 5
            s.stiffness = 900
            s.damping = 88
            s.duration = s.settlingDuration
            s.speed = Float(s.settlingDuration / duration)
            a = s
        } else {
            a = CABasicAnimation(keyPath: "transform")
            a.duration = duration
            a.timingFunction = timing
        }
        a.fromValue = NSValue(caTransform3D: from)
        a.toValue = NSValue(caTransform3D: to)
        return a
    }

    private func softTransform(from: CATransform3D, to: CATransform3D, duration: Double) -> CABasicAnimation {
        let s = CASpringAnimation(keyPath: "transform")
        s.mass = 3
        s.stiffness = 1000
        s.damping = 500
        s.duration = 0.5
        s.timingFunction = CAMediaTimingFunction(name: .linear)
        s.speed = Float(0.5 / max(0.001, duration))
        s.fromValue = NSValue(caTransform3D: from)
        s.toValue = NSValue(caTransform3D: to)
        return s
    }

    private func opacity(from: Float, to: Float, duration: Double, timing: CAMediaTimingFunction) -> CABasicAnimation {
        let o = CABasicAnimation(keyPath: "opacity")
        o.fromValue = from
        o.toValue = to
        o.duration = duration
        o.timingFunction = timing
        return o
    }

    package func appear(_ view: NSView, springPivot: () -> CGPoint?) {
        let (duration, timing) = motion(enter)
        let (name, scale) = (enter.name, enter.scale)
        let slide = LoomSlide(name)
        guard slide != nil || name == "grow" || name == "springGrow" || name == "nativeSoftGrow" || name == "fade" || name == "opacity" else { return }
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        if let slide {
            let offset = slide.offset(distance: scale, size: view.bounds.size, flipped: view.superview?.isFlipped ?? true)
            layer.add(LoomSlide.position(from: offset, to: .zero, spring: enter.curve == .spring, duration: duration, timing: timing), forKey: "loom.appear")
            if slide.fade {
                let fadeTiming = LoomSlide.fadeTiming(spring: enter.curve == .spring, timing: timing)
                layer.add(opacity(from: 0, to: layer.opacity, duration: duration, timing: fadeTiming), forKey: "loom.appearOpacity")
            }
            return
        }
        if name == "nativeSoftGrow" {
            let from = LoomNativeMotion.scaled(scale ?? 0.1, in: layer)
            layer.add(softTransform(from: from, to: layer.transform, duration: duration), forKey: "loom.appear")
            let fade = LoomNativeMotion.softFade(from: 0, to: layer.opacity)
            layer.add(fade, forKey: "loom.appearOpacity")
            return
        }
        if name == "grow" || name == "springGrow" {
            let spring = name == "springGrow"
            let pivot = spring ? springPivot() : nil
            let from = LoomNativeMotion.scaled(scale ?? 0.2, in: layer, pivot: pivot)
            layer.add(transform(from: from, to: layer.transform, spring: spring, duration: duration, timing: timing), forKey: "loom.appear")
        }
        layer.add(opacity(from: 0, to: layer.opacity, duration: duration, timing: timing), forKey: "loom.appearOpacity")
    }

    package static func softFade(from: Float, to: Float) -> CABasicAnimation {
        let o = CABasicAnimation(keyPath: "opacity")
        o.fromValue = from
        o.toValue = to
        o.duration = 0.2
        o.timingFunction = CAMediaTimingFunction(name: .easeOut)
        return o
    }

    package static func move(_ view: NSView, to frame: CGRect, curve: LoomCurve?) {
        guard let curve, curve.duration > 0 else {
            view.frame = frame
            return
        }
        switch curve.kind {
        case .spring:
            view.wantsLayer = true
            guard let layer = view.layer else {
                view.frame = frame
                return
            }
            let from = layer.presentation() ?? layer
            let position = from.position
            let bounds = from.bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            view.frame = frame
            CATransaction.commit()
            layer.add(curve.animation(keyPath: "position", from: NSValue(point: position), to: NSValue(point: layer.position)), forKey: "position")
            layer.add(curve.animation(keyPath: "bounds", from: NSValue(rect: bounds), to: NSValue(rect: layer.bounds)), forKey: "bounds")
        case let .timing(name):
            animate(view, to: frame, duration: curve.duration, timing: curve.timingFunction(name))
        case let .bezier(a, b, c, d):
            animate(view, to: frame, duration: curve.duration, timing: CAMediaTimingFunction(controlPoints: Float(a), Float(b), Float(c), Float(d)))
        }
    }

    private static func animate(_ view: NSView, to frame: CGRect, duration: Double, timing: CAMediaTimingFunction) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = timing
            ctx.allowsImplicitAnimation = true
            view.animator().frame = frame
        }
    }

    package func leave(_ view: NSView, live: @escaping (NSView) -> Bool) {
        guard let exit, let layer = view.layer else {
            view.removeFromSuperview()
            return
        }
        let (duration, timing) = motion(exit)
        let (name, scale) = (exit.name, exit.scale)
        let slide = LoomSlide(name)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak view] in
            guard let view else { return }
            if !live(view) { view.removeFromSuperview() }
            view.layer?.removeAnimation(forKey: "loom.retire")
            view.layer?.removeAnimation(forKey: "loom.retireScale")
            view.layer?.removeAnimation(forKey: "loom.retireSlide")
        }
        if let slide {
            let offset = slide.offset(distance: scale, size: view.bounds.size, flipped: view.superview?.isFlipped ?? true)
            let move = LoomSlide.position(from: .zero, to: offset, spring: exit.curve == .spring, duration: duration, timing: timing)
            move.fillMode = .forwards
            move.isRemovedOnCompletion = false
            layer.add(move, forKey: "loom.retireSlide")
        }
        if name == "nativeSoftShrink" {
            let fade = LoomNativeMotion.softFade(from: layer.presentation()?.opacity ?? layer.opacity, to: 0)
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            layer.add(fade, forKey: "loom.retire")
            let shrink = softTransform(from: layer.transform, to: LoomNativeMotion.scaled(scale ?? 0.1, in: layer), duration: duration)
            shrink.fillMode = .forwards
            shrink.isRemovedOnCompletion = false
            layer.add(shrink, forKey: "loom.retireScale")
        } else if slide == nil || slide?.fade == true {
            let fadeTiming: CAMediaTimingFunction = slide == nil ? timing : LoomSlide.fadeTiming(spring: exit.curve == .spring, timing: timing)
            let fade = opacity(from: layer.presentation()?.opacity ?? layer.opacity, to: 0, duration: duration, timing: fadeTiming)
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            layer.add(fade, forKey: "loom.retire")
        }
        if name == "shrink" || name == "springShrink" {
            let shrink = transform(from: layer.transform, to: LoomNativeMotion.scaled(scale ?? 0.2, in: layer), spring: name == "springShrink", duration: duration, timing: timing)
            shrink.fillMode = .forwards
            shrink.isRemovedOnCompletion = false
            layer.add(shrink, forKey: "loom.retireScale")
        }
        CATransaction.commit()
    }
}

public protocol LoomRowMotionHost: NSView {
    var renderMargins: (create: CGFloat, keep: CGFloat) { get set }
    var isRescaling: Bool { get }

    func rect(of element: Element) -> CGRect
    func nativeView(for element: Element) -> NSView?
    func rowImage(of layers: [CALayer], in frame: CGRect, relativeTo root: CALayer) -> CGImage?
}

public extension LoomRowMotionPolicy {
    var curve: CAMediaTimingFunctionName { CAMediaTimingFunctionName(rawValue: curveName) }
    var timing: CAMediaTimingFunction { CAMediaTimingFunction(name: curve) }
}

public final class LoomRowMotion {
    public typealias Policy = LoomRowMotionPolicy

    public static let positionKey = LoomRowMotionRuntimePlan.positionKey
    public static let boundsKey = LoomRowMotionRuntimePlan.boundsKey
    public static let enterKey = LoomRowMotionRuntimePlan.enterKey
    public static let clipKey = LoomRowMotionRuntimePlan.clipKey
    public static let innerKey = LoomRowMotionRuntimePlan.innerKey
    package static let fadeKey = LoomRowMotionRuntimePlan.fadeKey

    public let policy: Policy
    public var isActive: Bool { depth > 0 }

    public struct Target {
        public let layers: [CALayer]
        public var frame: CGRect
        public let isLayerless: Bool
        public let natives: [CALayer]
        public var hostedView: NSView?
        public var isClipping: Bool

        public init(layers: [CALayer], frame: CGRect, isLayerless: Bool, natives: [CALayer], hostedView: NSView? = nil, isClipping: Bool = false) {
            self.layers = layers
            self.frame = frame
            self.isLayerless = isLayerless
            self.natives = natives
            self.hostedView = hostedView
            self.isClipping = isClipping
        }
    }

    private var depth = 0
    private var captured: [AnyHashable: LoomRowCapture] = [:]
    private var ghosts: [AnyHashable: (image: CGImage, frame: CGRect)] = [:]
    private var fading: [AnyHashable: CALayer] = [:]
    private var pending = LoomRowMotionPlan()
    private var keepMargin = LoomRowKeepMargin()
    public var scheduleRestore: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    public init(policy: Policy) {
        self.policy = policy
    }

    public func begin<Host: LoomRowMotionHost>(view: Host?, removing: Set<AnyHashable> = [], reshaping: Set<AnyHashable> = [], targets: (Host, CALayer) -> [AnyHashable: Target]) {
        depth += 1
        guard depth == 1 else { return }
        captured.removeAll(keepingCapacity: true)
        ghosts.removeAll(keepingCapacity: true)
        pending = LoomRowMotionPlan()
        guard let view, !view.isRescaling, let root = view.layer else { return }
        let targets = targets(view, root)
        if !targets.isEmpty {
            let margins = view.renderMargins
            if let raised = keepMargin.raise(margins.keep, to: view.bounds.height) {
                view.renderMargins = (margins.create, raised)
            }
        }
        for (id, target) in targets {
            var drawnFrames: [ObjectIdentifier: CGRect] = [:]
            if target.hostedView == nil {
                for layer in target.layers where LoomRowMotionRuntimePlan.shouldCaptureDrawnLayer(isLayerless: target.isLayerless, isFirst: layer === target.layers.first) {
                    if let frame = Self.frame(of: layer, presented: true, in: root) {
                        drawnFrames[ObjectIdentifier(layer)] = frame
                    }
                }
            }
            var nativeFrames: [ObjectIdentifier: CGRect] = [:]
            for layer in target.natives {
                if let frame = Self.frame(of: layer, presented: true, in: root) {
                    nativeFrames[ObjectIdentifier(layer)] = frame
                }
            }
            var inner: [ObjectIdentifier: CGFloat] = [:]
            if target.hostedView == nil, reshaping.contains(id) {
                let motion = Self.innerMotion(presented: true, root: root)
                for layer in target.layers { motion.capture(layer, into: &inner) }
            }
            captured[id] = LoomRowCapture(frame: target.frame, wasClipping: target.isClipping, drawnFrames: drawnFrames, nativeFrames: nativeFrames, inner: inner)
            if removing.contains(id), let image = Self.snapshot(target, root: root, in: view) {
                ghosts[id] = (image, target.frame)
            }
        }
    }

    public func end<Host: LoomRowMotionHost>(_ motion: LoomRowMotionPlan, view: Host?, targets: (Host, CALayer) -> [AnyHashable: Target]) {
        pending.merge(motion)
        depth -= 1
        guard depth == 0 else { return }
        defer {
            if let view { restoreKeepMargin(in: view) }
            captured.removeAll(keepingCapacity: true)
            ghosts.removeAll(keepingCapacity: true)
            pending = LoomRowMotionPlan()
        }
        let motion = pending
        guard LoomRowMotionRuntimePlan.shouldRunEnd(hasMotion: !motion.isEmpty, hasFading: !fading.isEmpty, rescaling: view?.isRescaling == true), let view, let root = view.layer else { return }
        var targets = targets(view, root)
        if !fading.isEmpty {
            for id in targets.keys {
                fading.removeValue(forKey: id)?.removeFromSuperlayer()
            }
            guard !motion.isEmpty else { return }
        }
        let down = LoomRowMotionRuntimePlan.verticalDirection(isFlipped: view.isFlipped)
        let held = motion.anchor.flatMap { anchor in
            targets[anchor].flatMap { target in
                captured[anchor]?.heldShift(to: target.frame, drawnBy: target.isLayerless && target.hostedView == nil ? target.layers : nil) {
                    Self.frame(of: $0, presented: false, in: root)
                }
            }
        } ?? 0
        if held != 0 {
            targets = targets.mapValues { target in
                var shown = target
                shown.frame = LoomRowMotionRuntimePlan.shiftedFrame(target.frame, held: held)
                return shown
            }
        }
        func settled(_ layer: CALayer) -> CGRect? {
            Self.frame(of: layer, presented: false, in: root)?.offsetBy(dx: 0, dy: held)
        }
        CATransaction.begin()
        for (id, target) in targets {
            let previous = captured[id]
            let isHosted = target.hostedView != nil
            let entry = policy.entry(of: id, in: motion, captured: previous != nil, hosted: isHosted)
            let entering = entry.contains(.enters)
            let old = entry.start(captured: previous?.frame, target: target.frame, offset: motion.enterOffset[id], down: down)
            let fades = entry.contains(.fades)
            let reshaped = previous.map { policy.reshapes($0.frame, to: target.frame) } ?? false
            for layer in target.layers {
                if let old {
                    if let from = previous?.drawnFrames[ObjectIdentifier(layer)],
                       let to = settled(layer) {
                        moveDrawnLayer(layer, from: from, to: to, in: root, resizes: motion.resizes)
                    } else {
                        animate(layer, from: old, to: target.frame, root: root, entering: entering, resizes: motion.resizes)
                    }
                    if let previous, LoomRowMotionRuntimePlan.shouldHoldInner(reshaped: reshaped, entering: entering, hasInner: !previous.inner.isEmpty), let to = settled(layer) {
                        let start = previous.innerStart(of: layer, from: old, to: target.frame, settled: to)
                        holdInner(layer, start: start, end: to.minY, captured: previous.inner, root: root, shift: held)
                    }
                }
                if fades {
                    fadeIn(layer)
                }
            }
            if motion.resizes, reshaped, let previous {
                if policy.clips(id, in: motion, wasClipping: previous.wasClipping, hosted: isHosted) {
                    let row = LoomRowMotionRuntimePlan.shiftedFrame(target.frame, held: -held)
                    for layer in target.layers {
                        clip(layer, row: row, from: previous.frame.height, down: down, root: root)
                    }
                }
            }
            for layer in target.natives {
                if let old {
                    if !entering, let from = previous?.nativeFrames[ObjectIdentifier(layer)], let to = settled(layer) {
                        move(layer, from: from, to: to, root: root)
                    } else {
                        animate(layer, from: old, to: target.frame, root: root, entering: entering, resizes: false)
                    }
                }
                if fades {
                    fadeIn(layer)
                }
            }
        }
        for id in motion.fadeOut where targets[id] == nil {
            guard let ghost = ghosts[id] else { continue }
            let layer = CALayer()
            layer.contents = ghost.image
            layer.contentsGravity = .resize
            layer.frame = ghost.frame
            layer.zPosition = 1
            fading.updateValue(layer, forKey: id)?.removeFromSuperlayer()
            root.addSublayer(layer)
            layer.opacity = 0
            fadeOutGhost(layer, id: id)
        }
        CATransaction.commit()
    }

    private func fadeIn(_ layer: CALayer) {
        layer.add(Self.opacity(from: 0, to: layer.opacity, duration: policy.duration), forKey: Self.fadeKey)
    }

    package static func cancelEntrance(of element: Element, in view: some LoomRowMotionHost) {
        let layers = renderLayers(in: element)
        for layer in layers + nativeLayers(in: element, view: view, rowLayers: layers) {
            for key in [fadeKey, positionKey, enterKey, boundsKey] { layer.removeAnimation(forKey: key) }
        }
    }

    private func fadeOutGhost(_ layer: CALayer, id: AnyHashable) {
        let animation = Self.opacity(from: 1, to: 0, duration: policy.duration)
        animation.delegate = LoomAnimationCompletion { [weak self, weak layer] _ in
            layer?.removeFromSuperlayer()
            if let self, self.fading[id] === layer { self.fading.removeValue(forKey: id) }
        }
        layer.add(animation, forKey: Self.fadeKey)
    }

    private static func opacity(from: Float, to: Float, duration: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = NSNumber(value: from)
        animation.toValue = NSNumber(value: to)
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.isRemovedOnCompletion = true
        animation.fillMode = .forwards
        return animation
    }

    private func clip(_ layer: CALayer, row: CGRect, from old: CGFloat, down: CGFloat, root: CALayer) {
        let reused = layer.mask?.name == Self.clipKey ? layer.mask : nil
        guard layer.mask == nil || reused != nil, abs(old - row.height) > policy.resizeTolerance else { return }
        func region(_ height: CGFloat) -> CGRect {
            layer.convert(LoomRowCapture.clipRegion(of: row, height: height, down: down), from: root)
        }
        let start = region(old)
        let end = region(row.height)
        let mask = reused ?? CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.name = Self.clipKey
        mask.backgroundColor = NSColor.black.cgColor
        mask.frame = end
        layer.mask = mask
        CATransaction.commit()
        let bounds = Self.boundsAnimation(from: CGRect(origin: .zero, size: start.size), to: CGRect(origin: .zero, size: end.size))
        let position = Self.positionAnimation(from: CGPoint(x: start.midX, y: start.midY), to: CGPoint(x: end.midX, y: end.midY))
        let group = CAAnimationGroup()
        group.animations = [bounds, position]
        group.duration = policy.duration
        group.timingFunction = policy.timing
        group.isRemovedOnCompletion = true
        group.delegate = LoomAnimationCompletion { [weak layer, weak mask] finished in
            guard let layer, let mask, layer.mask === mask else { return }
            if finished || mask.animation(forKey: LoomRowMotion.clipKey) == nil { layer.mask = nil }
        }
        mask.removeAnimation(forKey: Self.clipKey)
        mask.add(group, forKey: Self.clipKey)
    }

    private func restoreKeepMargin(in view: some LoomRowMotionHost) {
        guard let restore = keepMargin.scheduleRestore() else { return }
        scheduleRestore(policy.duration) { [weak self, weak view] in
            guard let self, let keep = self.keepMargin.finish(restore, keep: view?.renderMargins.keep), let view else { return }
            view.renderMargins = (view.renderMargins.create, keep)
        }
    }

    private func animate(_ layer: CALayer, from old: CGRect, to new: CGRect, root: CALayer, entering: Bool, resizes: Bool) {
        guard let superlayer = layer.superlayer else { return }
        let sign = Self.axisSign(from: root, to: superlayer)
        let delta = (old.minY - new.minY) * sign
        move(layer, delta: NSMakePoint(0, delta), entering: entering)
        if resizes, !entering, layer.delegate is NSView, abs(old.height - new.height) > 0.25 {
            layer.removeAnimation(forKey: Self.boundsKey)
            let bounds = Self.boundsAnimation(from: NSMakeRect(layer.bounds.minX, layer.bounds.minY, layer.bounds.width, old.height), to: layer.bounds)
            bounds.duration = policy.duration
            bounds.timingFunction = policy.timing
            bounds.isRemovedOnCompletion = true
            layer.add(bounds, forKey: Self.boundsKey)
        }
    }

    public func move(_ layer: CALayer, from old: CGRect, to new: CGRect, root: CALayer) {
        guard let superlayer = layer.superlayer else { return }
        let a = superlayer.convert(old, from: root).origin
        let b = superlayer.convert(new, from: root).origin
        move(layer, delta: CGPoint(x: a.x - b.x, y: a.y - b.y))
    }

    private func moveDrawnLayer(_ layer: CALayer, from old: CGRect, to new: CGRect, in root: CALayer, resizes: Bool) {
        guard let superlayer = layer.superlayer else { return }
        let animatesBounds = resizes && layer.animation(forKey: "bounds") != nil
        let from = superlayer.convert(CGPoint(x: old.midX, y: animatesBounds ? old.midY : old.minY), from: root)
        let to = superlayer.convert(CGPoint(x: new.midX, y: animatesBounds ? new.midY : new.minY), from: root)
        if resizes {
            layer.removeAnimation(forKey: "position")
        }
        move(layer, delta: CGPoint(x: resizes ? from.x - to.x : 0, y: from.y - to.y))
    }

    private func move(_ layer: CALayer, delta: CGPoint, entering: Bool = false) {
        layer.removeAnimation(forKey: Self.positionKey)
        layer.removeAnimation(forKey: Self.enterKey)
        guard abs(delta.x) > 0.25 || abs(delta.y) > 0.25 else { return }
        layer.add(Self.slide(from: delta, duration: policy.duration, timing: policy.timing), forKey: entering ? Self.enterKey : Self.positionKey)
    }

    private static func boundsAnimation(from start: CGRect, to end: CGRect) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "bounds")
        animation.fromValue = NSValue(rect: start)
        animation.toValue = NSValue(rect: end)
        return animation
    }

    public static func positionAnimation(from start: CGPoint, to end: CGPoint) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "position")
        animation.fromValue = NSValue(point: start)
        animation.toValue = NSValue(point: end)
        return animation
    }

    public static func slide(from offset: CGPoint, duration: Double, timing: CAMediaTimingFunction) -> CABasicAnimation {
        let animation = positionAnimation(from: offset, to: .zero)
        animation.isAdditive = true
        animation.duration = duration
        animation.timingFunction = timing
        return animation
    }

    public static func verticalKeyframes(values: [NSValue], keyTimes: [NSNumber], duration: Double) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: "position")
        animation.values = values
        animation.keyTimes = keyTimes
        animation.calculationMode = .linear
        animation.isAdditive = true
        animation.duration = duration
        return animation
    }

    public static func glide(values: [CGFloat], keyTimes: [NSNumber], beginTime: Double, duration: Double) -> CAKeyframeAnimation {
        let animation = verticalKeyframes(values: values.map { NSValue(point: NSMakePoint(0, $0)) }, keyTimes: keyTimes, duration: duration)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        animation.beginTime = beginTime
        return animation
    }

    private static func innerMotion(presented: Bool, root: CALayer, shift: CGFloat = 0) -> LoomRowInnerMotion<CALayer> {
        LoomRowInnerMotion(children: { $0.sublayers ?? [] }, top: { (frame(of: $0, presented: presented, in: root)?.minY).map { $0 + shift } })
    }

    private static func movesItself(_ layer: CALayer) -> Bool {
        for key in layer.animationKeys() ?? [] where key != innerKey && key != positionKey && key != enterKey {
            guard let animation = layer.animation(forKey: key) as? CAPropertyAnimation, let path = animation.keyPath else { continue }
            if LoomRowLayers.movesLayer(path) { return true }
        }
        return false
    }

    private func holdInner(_ layer: CALayer, start: CGFloat, end: CGFloat, captured: [ObjectIdentifier: CGFloat], root: CALayer, shift: CGFloat) {
        Self.innerMotion(presented: false, root: root, shift: shift).hold(layer, start: start, end: end, captured: captured) { child, parent, distance in
            guard !Self.movesItself(child) else { return }
            child.removeAnimation(forKey: Self.innerKey)
            guard distance != 0 else { return }
            child.add(Self.slide(from: NSMakePoint(0, distance * Self.axisSign(from: root, to: parent)), duration: policy.duration, timing: policy.timing), forKey: Self.innerKey)
        }
    }

    private static func axisSign(from root: CALayer, to target: CALayer) -> CGFloat {
        let a = target.convert(CGPoint(x: 0, y: 0), from: root)
        let b = target.convert(CGPoint(x: 0, y: 1), from: root)
        return b.y - a.y >= 0 ? 1 : -1
    }

    public static func frame(of layer: CALayer, presented: Bool, in root: CALayer) -> CGRect? {
        guard let superlayer = layer.superlayer else { return nil }
        if presented, LoomLayerPresentation.evaluatesAnimations {
            return LoomLayerPresentation.frame(of: layer, in: root, through: gliding(above: layer, below: root))
        }
        if presented, let presentation = layer.presentation(), let ancestor = root.presentation() {
            if let content = gliding(above: layer, below: root), let moving = content.presentation() {
                return root.convert(presentation.convert(presentation.bounds, to: moving), from: content)
            }
            return presentation.convert(presentation.bounds, to: ancestor)
        }
        return root.convert(layer.frame, from: superlayer)
    }

    private static func gliding(above layer: CALayer, below root: CALayer) -> CALayer? {
        let key = LoomRowMotionRuntimePlan.glideKey
        var node = layer.superlayer
        while let current = node, current !== root {
            if current.animation(forKey: key) != nil { return current }
            node = current.superlayer
        }
        return nil
    }

    public static func hostedTarget(_ view: NSView, root: CALayer, presented: Bool) -> Target? {
        guard view.superview != nil, let layer = view.layer, let frame = frame(of: layer, presented: presented, in: root) else { return nil }
        return Target(layers: [layer], frame: frame, isLayerless: false, natives: [], hostedView: view)
    }

    public static func drawnTarget(of element: Element, view: some LoomRowMotionHost, root: CALayer, presented: Bool) -> Target? {
        let layers = renderLayers(in: element)
        let natives = nativeLayers(in: element, view: view, rowLayers: layers)
        let rowLayer = element.renderObject as? CALayer
        var frame = rowLayer.flatMap { Self.frame(of: $0, presented: presented, in: root) } ?? view.rect(of: element)
        var isClipping = false
        if presented {
            if rowLayer == nil,
               let moving = (layers + natives).first(where: { $0.animation(forKey: positionKey) != nil || $0.animation(forKey: enterKey) != nil }),
               let from = Self.frame(of: moving, presented: true, in: root), let to = Self.frame(of: moving, presented: false, in: root) {
                frame.origin.y += from.minY - to.minY
            }
            if let layer = layers.first(where: { $0.mask?.name == clipKey }), let mask = layer.mask, let shown = LoomLayerPresentation.shownBounds(of: mask) {
                frame.size.height = layer.convert(CGRect(origin: .zero, size: shown.size), to: root).height
                isClipping = true
            }
        }
        guard !layers.isEmpty || !natives.isEmpty else { return nil }
        return Target(layers: layers, frame: frame, isLayerless: rowLayer == nil, natives: natives, isClipping: isClipping)
    }

    public static func renderLayers(in element: Element) -> [CALayer] {
        LoomRowLayers.drawn(in: element, parent: \.superlayer)
    }

    public static func nativeLayers(in element: Element, view: some LoomRowMotionHost, rowLayers: [CALayer]) -> [CALayer] {
        LoomRowLayers.hosted(in: element, outside: rowLayers, parent: \.superlayer) { view.nativeView(for: $0)?.layer }
    }

    private static func snapshot(_ target: Target, root: CALayer, in host: some LoomRowMotionHost) -> CGImage? {
        let layers = target.layers + target.natives
        guard layers.contains(where: { !$0.isHidden }) else { return nil }
        if let view = target.hostedView, !view.isHidden, view.bounds.width >= 1, view.bounds.height >= 1,
           let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep.cgImage
        }
        return host.rowImage(of: layers, in: target.frame, relativeTo: root)
    }
}

public final class LoomGlideFollower {
    public enum Outcome {
        case installed
        case shifted
        case kept
        case stopped
    }

    private struct Installed {
        weak var layer: CALayer?
        let trail: LoomGlideTrail
    }

    public let key: String
    private let shiftKey: String
    private var installed: [ObjectIdentifier: Installed] = [:]

    public init(key: String) {
        self.key = key
        shiftKey = key + ".shift"
    }

    public var isEmpty: Bool { installed.isEmpty }

    @discardableResult
    public func follow(_ layer: CALayer, times: [CFTimeInterval], values: [CGFloat], base: CGFloat, content: CALayer) -> Outcome {
        let id = ObjectIdentifier(layer)
        let current = installed[id].flatMap { $0.layer === layer && layer.animation(forKey: key) != nil ? $0.trail : nil }
        switch LoomGlideTrail.step(from: current, times: times, values: values, base: base, begin: { layer.convertTime($0, from: content) }) {
        case .stop:
            stop(layer)
            return .stopped
        case .keep:
            if layer.animation(forKey: shiftKey) != nil { layer.removeAnimation(forKey: shiftKey) }
            return .kept
        case let .shift(shift, trail):
            let offset = CGPoint(x: 0, y: shift)
            let animation = LoomRowMotion.positionAnimation(from: offset, to: offset)
            animation.isAdditive = true
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            animation.beginTime = trail.begin
            animation.duration = trail.span
            layer.add(animation, forKey: shiftKey)
            return .shifted
        case let .install(trail):
            layer.removeAnimation(forKey: shiftKey)
            if installed.count > 64 { installed = installed.filter { $0.value.layer != nil } }
            installed[id] = Installed(layer: layer, trail: trail)
            layer.add(LoomRowMotion.glide(values: values, keyTimes: trail.keyTimes.map { NSNumber(value: $0) }, beginTime: trail.begin, duration: trail.span), forKey: key)
            return .installed
        }
    }

    public func stop(_ layer: CALayer) {
        guard !installed.isEmpty, installed.removeValue(forKey: ObjectIdentifier(layer)) != nil else { return }
        layer.removeAnimation(forKey: key)
        layer.removeAnimation(forKey: shiftKey)
    }

    public func stopAll() {
        guard !installed.isEmpty else { return }
        for entry in installed.values {
            entry.layer?.removeAnimation(forKey: key)
            entry.layer?.removeAnimation(forKey: shiftKey)
        }
        installed.removeAll()
    }

    public func forgetAll() {
        installed.removeAll()
    }
}
