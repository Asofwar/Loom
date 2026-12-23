import Foundation
import LoomCore
import LoomGeometry

protocol Blended: Equatable {
    func blended(_ to: Self, _ t: Double) -> Self
}

extension Double: Blended {
    func blended(_ to: Double, _ t: Double) -> Double { self + (to - self) * t }
}

extension CGPoint: Blended {
    func blended(_ to: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: Double(x).blended(Double(to.x), t), y: Double(y).blended(Double(to.y), t)) }
}

extension CGSize: Blended {
    func blended(_ to: CGSize, _ t: Double) -> CGSize {
        CGSize(width: max(0, Double(width).blended(Double(to.width), t)), height: max(0, Double(height).blended(Double(to.height), t)))
    }
}

extension Insets: Blended {
    func blended(_ to: Insets, _ t: Double) -> Insets {
        func side(_ from: CGFloat, _ to: CGFloat) -> CGFloat { max(0, CGFloat(Double(from).blended(Double(to), t))) }
        return Insets(top: side(top, to.top), leading: side(leading, to.leading), bottom: side(bottom, to.bottom), trailing: side(trailing, to.trailing))
    }
}

extension Radii: Blended {
    func blended(_ to: Radii, _ t: Double) -> Radii {
        var out = Radii()
        out.tl = max(0, tl.blended(to.tl, t))
        out.tr = max(0, tr.blended(to.tr, t))
        out.br = max(0, br.blended(to.br, t))
        out.bl = max(0, bl.blended(to.bl, t))
        return out
    }
}

extension LoomRotation3D: Blended {
    func blended(_ to: LoomRotation3D, _ t: Double) -> LoomRotation3D {
        var out = to
        for axis in 0..<3 {
            out.degrees[axis] = to.degrees[axis] - (to.degrees[axis] - degrees[axis]).remainder(dividingBy: 360) * (1 - t)
        }
        out.depth = (isZero ? to.depth : depth).blended(to.isZero ? depth : to.depth, t)
        return out
    }
}

struct Turn: Blended {
    var sx = 1.0, sy = 1.0, angle = 0.0, x = 0.0, y = 0.0
    var spin = LoomRotation3D()
    let anchor: CGPoint, inset: Insets

    init(_ e: Element) {
        let s = e.style
        sx = Double(s.scale * s.scaleX) * (s.flipsForRightToLeft ? -1 : 1)
        sy = Double(s.scale * s.scaleY)
        angle = Double(s.rotation)
        x = Double(s.offsetX)
        y = Double(s.offsetY)
        if s.rotation3D != .null, let rotation = LoomRotation3D(s.rotation3D) { spin = rotation }
        anchor = s.transformAnchor
        switch e.kind {
        case .divider, .image, .media, .segments, .spinner, .svg: inset = s.padding
        default: inset = Insets()
        }
    }

    func blended(_ to: Turn, _ t: Double) -> Turn {
        var out = to
        out.sx = sx.blended(to.sx, t)
        out.sy = sy.blended(to.sy, t)
        out.angle = angle + (to.angle - angle).remainder(dividingBy: 360) * t
        out.x = x.blended(to.x, t)
        out.y = y.blended(to.y, t)
        if spin != to.spin { out.spin = spin.blended(to.spin, t) }
        return out
    }

    var facesAway: Bool { !spin.isZero && spin.transform.facesAway }

    func pose(_ frame: CGRect) -> Affine {
        let place = Affine.translation(Double(frame.minX), Double(frame.minY))
        guard sx != 1 || sy != 1 || angle != 0 || x != 0 || y != 0 || !spin.isZero else { return place }
        let width = max(0, frame.width - inset.horizontal), height = max(0, frame.height - inset.vertical)
        let w = Double(inset.leading + width * anchor.x), h = Double(inset.top + height * anchor.y)
        var pose = Affine.translation(-w, -h)
        if !spin.isZero { pose = pose.then(Affine(flat: spin.transform.flattened(around: CGPoint(x: width * (0.5 - anchor.x), y: height * (0.5 - anchor.y))))) }
        return pose.then(.rotation(angle * .pi / 180)).then(.scale(sx, sy)).then(.translation(w + x, h + y)).then(place)
    }
}

struct Tone: Blended {
    var color: ColorRef?
    var ink: Ink?
    var state = false

    static func == (a: Tone, b: Tone) -> Bool { a.color == b.color }

    func blended(_ to: Tone, _ t: Double) -> Tone {
        let from = ink ?? to.ink?.opaque(0), end = to.ink ?? ink?.opaque(0)
        guard var from, var end else { return to }
        if from.a == 0 { from = end.opaque(0) }
        if end.a == 0 { end = from.opaque(0) }
        return Tone(color: to.color, ink: from.mixed(end, max(0, min(1, t))), state: to.state)
    }
}

struct Track<Value: Blended> {
    private(set) var target: Value
    private var start: (value: Value, time: Double, curve: LoomCurve)?

    init(_ value: Value) { target = value }

    func value(at time: Double) -> Value {
        guard let start else { return target }
        return start.value.blended(target, start.curve.progress(at: time - start.time))
    }

    mutating func aim(_ value: Value, _ curve: LoomCurve?, at time: Double) -> Value {
        if let start, time - start.time >= start.curve.delay + start.curve.duration { self.start = nil }
        if value != target { start = curve.map { (value: self.value(at: time), time: time, curve: $0) } }
        target = value
        return self.value(at: time)
    }

    var running: Bool { start != nil }
}

extension Track where Value == CGPoint {
    mutating func carry(to point: CGPoint) {
        if let start {
            let value = CGPoint(x: start.value.x + point.x - target.x, y: start.value.y + point.y - target.y)
            self.start = (value, start.time, start.curve)
        }
        target = point
    }
}

struct Shown {
    var frame: CGRect
    var padding: Insets
    var opacity: Double
    var turn: Turn
    var radii: Radii
    var fill: Tone
    var border: Double
    var edge: Tone
    var dividerInk: Ink?
    var gradientColors: [Ink]?
    var gradientStops: [Double]?
    var gradientAngle: Double?
    var blur: Double?
    var shadowOpacity: Double?
    var pathFrame: PathFrame?
    var pathStroke: StrokeTrim?
    var dashPhase: Double?
}

private struct KeyframeFill {
    let colors: [ColorRef?]
    let segments: LoomKeyframeSegments

    init?(_ frames: LoomKeyframes, for element: Element) {
        let shape = element.kind == .rect || element.kind == .circle || element.kind == .divider || !element.style.pathData.isEmpty
        let name = shape && frames.colors["foreground"] != nil ? "foreground" : "background"
        guard let values = frames.colors[name], values.count >= 2 else { return nil }
        colors = values.map { ColorRef($0) }
        segments = LoomKeyframeSegments(count: values.count, in: frames, named: name)
    }

    func ink(at progress: Double, palette: Palette) -> Ink? {
        guard let part = segments.sample(at: progress), part.fraction.isFinite else { return nil }
        func resolve(_ i: Int) -> Ink {
            colors[i].map { palette.ink($0, "text") } ?? Ink(0, 0, 0, 0)
        }
        if part.fraction <= 0 { return resolve(part.from) }
        if part.fraction >= 1 { return resolve(part.to) }
        return resolve(part.from).mixedPremultiplied(resolve(part.to), part.fraction)
    }
}

private struct GradientTrack<Item> {
    let frames: [[Item]]
    let segments: LoomKeyframeSegments

    init?(_ k: LoomKeyframes, name: String, decode: ([Value]) -> [Item]) {
        guard let source = k.lists[name], source.count >= 2 else { return nil }
        let rows = source.map { decode($0.asList ?? []) }
        guard let first = rows.first, !first.isEmpty, rows.allSatisfy({ $0.count == first.count }) else { return nil }
        frames = rows
        segments = LoomKeyframeSegments(count: rows.count, in: k, named: name)
    }

    func sample<Output>(_ progress: Double, count: Int, mix: (Item, Item, Double) -> Output) -> [Output]? {
        guard frames[0].count == count, let part = segments.sample(at: progress), part.fraction.isFinite else { return nil }
        let t = min(1, max(0, part.fraction))
        return zip(frames[part.from], frames[part.to]).map { mix($0.0, $0.1, t) }
    }
}

struct PathFrame {
    let content: VectorContent
    let node: VectorNode

    init?(_ data: String) {
        guard let content = Images.compilePath(data)?.content,
              let node = content.nodes.first(where: { !$0.group && $0.verbCount > 0 }) else { return nil }
        self.content = content
        self.node = node
    }

    private init(content: VectorContent, node: VectorNode) {
        self.content = content
        self.node = node
    }

    fileprivate func blended(_ other: PathFrame, by fraction: Double) -> PathFrame {
        if fraction == 0 { return self }
        if fraction == 1 { return other }
        var result = content
        result.points = zip(content.points, other.content.points).map { a, b in
            Float(Double(a) + (Double(b) - Double(a)) * fraction)
        }
        return PathFrame(content: result, node: node)
    }
}

private struct PathTrack {
    let frames: [PathFrame]
    let segments: LoomKeyframeSegments
    let discrete: Bool

    init?(_ k: LoomKeyframes) {
        guard let values = k.lists["path"], values.count >= 2 else { return nil }
        var decoded: [PathFrame] = []
        for value in values {
            guard let data = value.asString, let frame = PathFrame(data) else { return nil }
            decoded.append(frame)
        }
        frames = decoded
        segments = LoomKeyframeSegments(count: decoded.count, in: k, named: "path")
        let first = decoded[0].content
        discrete = decoded.dropFirst().contains {
            $0.content.verbs != first.verbs || $0.content.points.count != first.points.count
        }
    }

    func sample(_ progress: Double) -> PathFrame? {
        guard progress.isFinite else { return nil }
        if discrete {
            let index = Int(min(1, max(0, progress)) * Double(frames.count))
            return frames[min(index, frames.count - 1)]
        }
        guard let part = segments.sample(at: progress), part.fraction.isFinite else { return nil }
        return frames[part.from].blended(frames[part.to], by: part.fraction)
    }
}

private struct KeyframeTracks {
    let x, y, rotation, scale, scaleX, scaleY, opacity, cornerRadius, width, height, blur, shadowOpacity: LoomKeyframeTrack?
    let lineWidth, lineDashPhase, strokeStart, strokeEnd: LoomKeyframeTrack?
    let isEmpty: Bool

    init(_ k: LoomKeyframes, for style: ElementStyle) {
        var count = 0
        func track(_ name: String, when used: Bool = true, _ shown: (Double) -> Double = { $0 }) -> LoomKeyframeTrack? {
            guard used, let values = k.values[name], !values.isEmpty else { return nil }
            count += 1
            return LoomKeyframeTrack(values.map(shown), in: k, named: name)
        }
        let hasPath = !style.pathData.isEmpty
        x = track("x")
        y = track("y")
        rotation = track("rotation")
        scale = track("scale")
        scaleX = track("scaleX")
        scaleY = track("scaleY")
        opacity = track("opacity")
        cornerRadius = track("cornerRadius")
        width = track("width")
        height = track("height")
        blur = track("blur") { min(200, max(0, $0)) }
        shadowOpacity = track("shadowOpacity", when: style.shadow > 0 || !style.shadowStyle.isNull)
        lineWidth = track("lineWidth", when: hasPath) { StrokeTrim.keyframe("lineWidth", $0) }
        lineDashPhase = track("lineDashPhase", when: hasPath && !style.dash.isNull) { StrokeTrim.keyframe("lineDashPhase", $0) }
        strokeStart = track("strokeStart", when: hasPath) { StrokeTrim.keyframe("strokeStart", $0) }
        strokeEnd = track("strokeEnd", when: hasPath) { StrokeTrim.keyframe("strokeEnd", $0) }
        isEmpty = count == 0
    }
}

private struct DesktopKeyframes {
    let path: PathTrack?
    let source: LoomKeyframes
    let clock: LoomKeyframeClock
    let tracks: KeyframeTracks
    let fill: KeyframeFill?
    let gradientColors: GradientTrack<ColorRef?>?
    let gradientStops: GradientTrack<Double>?
    let gradientAngle: LoomKeyframeTrack?

    init(_ k: LoomKeyframes, for element: Element, at now: Double) {
        path = element.style.pathData.isEmpty ? nil : PathTrack(k)
        gradientColors = GradientTrack<ColorRef?>(k, name: "gradientColors") { list in
            let colors = list.map { ColorRef($0) }
            return colors.count == 1 ? colors + colors : colors
        }
        gradientStops = GradientTrack<Double>(k, name: "gradientStops") { list in list.map { $0.asDouble ?? 0 } }
        gradientAngle = k.values["startAngle"].flatMap { values in
            values.count >= 2 ? LoomKeyframeTrack(values, in: k, named: "startAngle") : nil
        }
        fill = k.colors.isEmpty ? nil : KeyframeFill(k, for: element)
        source = k
        var start = (k.since ?? now) + k.delay
        if k.globalPhase && k.since == nil {
            let period = max(0.001, k.duration) * (k.autoreverse ? 2 : 1)
            start -= start.truncatingRemainder(dividingBy: period)
        }
        clock = LoomKeyframeClock(k, start: start)
        tracks = KeyframeTracks(k, for: element.style)
    }

    func apply(_ e: Element, to look: inout Shown, palette: Palette, at now: Double) -> Bool {
        let scrub = e.style.scrub.map { Double($0) }
        guard let u = scrub ?? clock.progress(at: now) else { return false }
        if gradientColors != nil || gradientStops != nil || gradientAngle != nil,
           let gradient = e.style.gradient.fields, let count = gradient["colors"]?.asList?.count, count > 0 {
            #if !os(Android)
            if let angle = gradientAngle?.value(at: u), angle.isFinite, gradient["type"]?.asString == "conic" {
                look.gradientAngle = angle
            }
            #endif
            look.gradientColors = gradientColors?.sample(u, count: max(2, count)) { a, b, t in
                palette.ink(a, "clear").mixedPremultiplied(palette.ink(b, "clear"), t)
            }
            look.gradientStops = gradientStops?.sample(u, count: max(2, count)) { a, b, t in a + (b - a) * t }
        }
        if !e.style.pathData.isEmpty { look.pathFrame = path?.sample(u) }
        guard look.pathFrame != nil || fill != nil || !tracks.isEmpty || look.gradientColors != nil || look.gradientStops != nil || look.gradientAngle != nil else { return false }
        func sample(_ track: LoomKeyframeTrack?) -> Double? {
            guard let value = track?.value(at: u), value.isFinite else { return nil }
            return value
        }
        if !e.style.pathData.isEmpty {
            if let value = sample(tracks.lineWidth) { look.border = max(0, value) }
            look.dashPhase = sample(tracks.lineDashPhase)
            let start = sample(tracks.strokeStart), end = sample(tracks.strokeEnd)
            if start != nil || end != nil {
                let trim = StrokeTrim(e.style.stroke)
                look.pathStroke = StrokeTrim(start: start ?? trim.start, end: end ?? trim.end)
            }
        }
        if let value = sample(tracks.blur) { look.blur = min(200, max(0, value)) }
        if let value = sample(tracks.shadowOpacity) { look.shadowOpacity = min(1, max(0, value)) }
        if let value = sample(tracks.opacity) { look.opacity = min(1, max(0, value)) }
        if let value = sample(tracks.x) { look.turn.x = e.mirroredInParent ? -value : value }
        if let value = sample(tracks.y) { look.turn.y = value }
        if let value = sample(tracks.rotation) { look.turn.angle = value }
        let scale = sample(tracks.scale)
        if let value = sample(tracks.scaleX) ?? scale { look.turn.sx = e.style.flipsForRightToLeft ? -value : value }
        if let value = sample(tracks.scaleY) ?? scale { look.turn.sy = value }
        look.frame = LoomKeyframeSizes.frame(look.frame, width: sample(tracks.width), height: sample(tracks.height), anchor: e.style.transformAnchor, movesAnchor: e.style.anchor == .null)
        if let value = sample(tracks.cornerRadius) { look.radii = Radii(max(0, value)) }
        if let ink = fill?.ink(at: u, palette: palette) {
            if e.kind == .divider { look.dividerInk = ink }
            else { look.fill.ink = ink }
        }
        return scrub == nil
    }
}

final class Animations {
    private final class Motion {
        struct Rest {
            let stamp: UInt32
            let generation: Int
            let frame: CGRect
            let reduced: Bool
            let look: Shown
        }

        weak var element: Element?
        let link: ElementLink
        let host: ObjectIdentifier?
        var frames: DesktopKeyframes?
        var settling: SettlingKeyframes?
        var rest: Rest?
        var paint = 0
        var center: Track<CGPoint>, size: Track<CGSize>, padding: Track<Insets>, opacity: Track<Double>, turn: Track<Turn>
        var radii: Track<Radii>, fill: Track<Tone>, border: Track<Double>, edge: Track<Tone>

        init(_ e: Element, _ look: Shown) {
            element = e
            link = e.link
            host = e.layoutParent.map(ObjectIdentifier.init)
            center = Track(CGPoint(x: look.frame.midX, y: look.frame.midY))
            size = Track(look.frame.size)
            padding = Track(look.padding)
            opacity = Track(look.opacity)
            turn = Track(look.turn)
            radii = Track(look.radii)
            fill = Track(look.fill)
            border = Track(look.border)
            edge = Track(look.edge)
        }

        var running: Bool {
            center.running || size.running || padding.running || opacity.running || turn.running || radii.running || fill.running || border.running || edge.running
        }
    }

    enum Resting {
        case still
        case playing(Shown)
    }

    private let nodes: [Bool]
    private let isUsed: Bool
    private var motions: [ObjectIdentifier: Motion] = [:]
    private var painted = 0
    private var offsets: [ObjectIdentifier: CGPoint] = [:]
    private var lastOffsets: [ObjectIdentifier: CGPoint] = [:]
    private var paint = 0
    private var time = 0.0
    private var still = false
    private var tracking = false
    private var size = CGSize.zero
    var carried = false
    weak var reordered: Element?

    init(_ document: Document) {
        nodes = document.nodes.map { $0.props.contains { $0.key == .animation || $0.key == .colorAnimation || $0.key == .keyframes } }
        isUsed = nodes.contains(true)
    }

    func covers(_ e: Element) -> Bool {
        guard isUsed else { return false }
        let node = Int(e.node)
        return nodes.indices.contains(node) && nodes[node]
    }

    func begin(at time: Double, size: CGSize, tracking: Bool) {
        guard isUsed else { return }
        if painted < motions.count { motions = motions.filter { $0.value.paint == paint } }
        painted = 0
        paint += 1
        still = size != self.size
        self.tracking = tracking
        self.time = time
        self.size = size
        swap(&offsets, &lastOffsets)
        offsets.removeAll(keepingCapacity: true)
        carried = false
    }

    func moves(_ e: Element) -> Bool { motions[ObjectIdentifier(e)].map { $0.center.running || $0.size.running || $0.turn.running } ?? false }

    func scrolled(_ e: Element) -> Bool {
        guard isUsed else { return false }
        let id = ObjectIdentifier(e)
        offsets[id] = e.scrollOffset
        return lastOffsets[id].map { $0 != e.scrollOffset } ?? false
    }

    private func motion(of e: Element) -> Motion? {
        guard let motion = motions[ObjectIdentifier(e)], motion.element === e, motion.link === e.link, motion.host == e.layoutParent.map(ObjectIdentifier.init) else { return nil }
        if motion.paint != paint {
            motion.paint = paint
            painted += 1
        }
        return motion
    }

    private func play(_ motion: Motion, _ e: Element, _ look: Shown, _ palette: Palette) -> (look: Shown, running: Bool) {
        var output = look
        if motion.settling?.apply(to: &output, at: time) == false { motion.settling = nil }
        let playing = motion.frames?.apply(e, to: &output, palette: palette, at: time) == true
        return (output, playing || motion.settling != nil || motion.running)
    }

    private func changeKeyframes(of motion: Motion, _ e: Element, _ look: Shown, _ palette: Palette) {
        if let old = motion.frames {
            var left = look
            _ = motion.settling?.apply(to: &left, at: time)
            motion.settling = !still && old.apply(e, to: &left, palette: palette, at: time) ? SettlingKeyframes(leaving: old.source, shown: left, at: time) : nil
        }
        motion.frames = e.style.keyframes.map { DesktopKeyframes($0, for: e, at: time) }
    }

    func resting(_ e: Element, palette: Palette, generation: Int, reduced: Bool) -> Resting? {
        guard let motion = motion(of: e), let rest = motion.rest, rest.stamp == e.styleStamp, rest.generation == generation, rest.reduced == reduced, rest.frame == e.frame else { return nil }
        guard motion.frames != nil || motion.settling != nil else { return .still }
        let (look, running) = play(motion, e, rest.look, palette)
        return running ? .playing(look) : .still
    }

    func shown(_ e: Element, _ look: Shown, palette: Palette, generation: Int, reduced: Bool) -> (look: Shown, running: Bool) {
        let s = e.style
        func present(_ motion: Motion, _ model: Shown) -> (Shown, Bool) {
            guard !reduced else {
                (motion.frames, motion.settling) = (nil, nil)
                return (model, motion.running)
            }
            if motion.frames?.source != s.keyframes { changeKeyframes(of: motion, e, model, palette) }
            return play(motion, e, model, palette)
        }
        guard let motion = motion(of: e) else {
            let made = Motion(e, look)
            made.paint = paint
            if motions.updateValue(made, forKey: ObjectIdentifier(e))?.paint != paint { painted += 1 }
            return present(made, look)
        }
        let lands = still || tracking
        let curve = lands || s.animation <= 0 ? nil : s.animationCurve ?? LoomCurve(kind: .timing("default"), duration: s.animation, delay: 0)
        let recolor = lands ? nil : s.colorCurve ?? curve
        let center = CGPoint(x: look.frame.midX, y: look.frame.midY)
        let slides = reordered != nil && e.layoutParent === reordered
        if slides || carried && (e.layoutParentKind == .list || e.layoutParentKind == .hlist) { motion.center.carry(to: center) }
        let state = look.fill.state || motion.fill.target.state
        let hover = still || s.animation <= 0 ? nil : LoomCurve(kind: .timing("easeOut"), duration: s.animation, delay: 0)
        var out = look
        let size = motion.size.aim(look.frame.size, curve, at: time), middle = motion.center.aim(center, curve, at: time)
        if motion.size.running || motion.center.running {
            out.frame = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
        }
        out.padding = motion.padding.aim(look.padding, curve, at: time)
        out.opacity = max(0, min(1, motion.opacity.aim(look.opacity, curve, at: time)))
        out.turn = motion.turn.aim(look.turn, curve, at: time)
        out.radii = motion.radii.aim(look.radii, curve, at: time)
        out.fill = motion.fill.aim(look.fill, state ? hover : recolor, at: time)
        out.border = max(0, motion.border.aim(look.border, curve, at: time))
        out.edge = motion.edge.aim(look.edge, recolor, at: time)
        let rests = !motion.running && !look.fill.state && s.scrub == nil
        motion.rest = rests ? Motion.Rest(stamp: e.styleStamp, generation: generation, frame: e.frame, reduced: reduced, look: out) : nil
        return present(motion, out)
    }
}
