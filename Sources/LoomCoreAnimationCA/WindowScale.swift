import Foundation
import LoomCore
import LoomGeometry

public protocol LoomScaledContent: LoomHost {
    var autoresizesSubviews: Bool { get }
    var needsLayout: Bool { get set }
    func setBoundsSize(_ size: CGSize)
    func resizeSubviews(withOldSize size: CGSize)
    func layoutSubtreeIfNeeded()
}

public protocol LoomScaledWindow: LoomHostWindow {
    var minSize: CGSize { get set }
    var maxSize: CGSize { get }
    var scaledContent: LoomScaledContent? { get }
}

package extension LoomScaledWindow {
    var loomRasterScale: CGFloat { LoomWindowScale.shared.metrics(for: self).density }
}

package protocol LoomScaledDocument: LoomHost {
    var scaledWindow: LoomScaledWindow? { get }
    var scaleController: LoomWindowScale? { get set }
    var isRescaling: Bool { get set }
    var isCommitted: Bool { get }
    var renderPasses: Int { get }
    func prepareScale(_ metrics: LoomInterfaceScale) -> Bool
    func renderAtNewScale()
    func notifyThemeListeners()
}

public final class LoomWindowScale: NSObject {
    public static let shared = LoomWindowScale()
    public static let didChange = Notification.Name("LoomWindowScaleDidChange")
    public static let didLayout = Notification.Name("LoomWindowScaleDidLayout")
    private final class State {
        let documents = NSHashTable<AnyObject>.weakObjects()
        var scale: LoomWindowScaleState

        init(_ window: LoomScaledWindow) {
            scale = LoomWindowScaleState(backing: window.backingScaleFactor)
        }
    }

    private let states = NSMapTable<AnyObject, State>.weakToStrongObjects()
    private var display: ((LoomScaledWindow) -> CGRect?)?
    public private(set) var percent = LoomWindowScalePlan.defaultPercent

    package override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(activated), name: LoomWindowEvents.becameKey, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(resized), name: LoomWindowEvents.resized, object: nil)
        for event in LoomWindowEvents.changedDisplay {
            NotificationCenter.default.addObserver(self, selector: #selector(refreshWindow), name: event, object: nil)
        }
    }

    public func install(on window: LoomScaledWindow, percent: Int, display: @escaping (LoomScaledWindow) -> CGRect?) {
        self.display = display
        self.percent = percent
        register(window)
    }

    public func setPercent(_ value: Int) {
        guard value != percent else { return }
        percent = value
        refresh()
    }

    public func refresh() {
        apply(states.keyEnumerator().allObjects.compactMap { $0 as? LoomScaledWindow })
    }

    public func metrics(for window: LoomScaledWindow) -> LoomInterfaceScale {
        (states.object(forKey: window)?.scale ?? LoomWindowScaleState(backing: window.backingScaleFactor)).metrics
    }

    public func setMinimum(_ size: CGSize, for window: LoomScaledWindow) {
        guard let state = states.object(forKey: window) else { window.minSize = size; return }
        state.scale.setMinimum(size)
        updateMinimum(window, state: state, available: display?(window)?.size ?? .zero)
    }

    private func updateMinimum(_ window: LoomScaledWindow, state: State, available: CGSize) {
        if let size = state.scale.takeMinimum(frame: window.frame.size, maximum: window.maxSize, available: available) { window.minSize = size }
    }

    @objc private func activated(_ notification: Notification) {
        guard let window = notification.object as? LoomScaledWindow, states.object(forKey: window) == nil, display?(window) != nil else { return }
        register(window)
    }

    @objc private func resized(_ notification: Notification) {
        guard let window = notification.object as? LoomScaledWindow, let state = states.object(forKey: window),
              state.scale.followsResize else { return }
        resizeContent(window, state: state)
    }

    private func resizeContent(_ window: LoomScaledWindow, state: State, from old: CGSize? = nil) {
        guard let root = window.scaledContent else { return }
        let resize = state.scale.resize(root: root.frame.size, bounds: root.bounds.size, autoresizesSubviews: root.autoresizesSubviews, from: old)
        if let size = resize.bounds { root.setBoundsSize(size) }
        if let size = resize.subviewsFrom { root.resizeSubviews(withOldSize: size) }
        root.needsLayout = true
    }

    @objc private func refreshWindow(_ notification: Notification) {
        guard let window = notification.object as? LoomScaledWindow, states.object(forKey: window) != nil else { return }
        apply([window])
    }

    private func register(_ window: LoomScaledWindow) {
        if states.object(forKey: window) == nil { states.setObject(State(window), forKey: window) }
        apply([window])
    }

    package func attach(_ view: LoomScaledDocument, to window: LoomScaledWindow) {
        guard display != nil else { return }
        if states.object(forKey: window) == nil {
            guard display?(window) != nil else { return }
            register(window)
        }
        guard let state = states.object(forKey: window) else { return }
        view.scaleController = self
        state.documents.add(view)
        if view.prepareScale(state.scale.metrics), view.isCommitted { view.renderAtNewScale() }
    }

    private func apply(_ windows: [LoomScaledWindow]) {
        LoomLayerTransaction.joinRunLoopCommit()
        LoomLayerTransaction.still {
            LoomLayerTransaction.setDuration(0)
            for window in windows { apply(window) }
        }
    }

    private func apply(_ window: LoomScaledWindow) {
        guard let state = states.object(forKey: window), let root = window.scaledContent else { return }
        let available = display?(window) ?? .zero
        let next = LoomInterfaceScale(percent: percent, backing: window.backingScaleFactor, display: available.size)
        guard let previous = state.scale.begin(next) else { return }
        defer { state.scale.end() }
        updateMinimum(window, state: state, available: available.size)
        guard previous != next else { return }
        let documents = state.documents.allObjects.compactMap { ($0 as? LoomScaledDocument).flatMap { $0.scaledWindow === window ? $0 : nil } }
        for view in documents { view.isRescaling = true }
        defer { for view in documents { view.isRescaling = false } }
        NotificationCenter.default.post(name: Self.didChange, object: window)
        let pending = documents.compactMap { view -> (LoomScaledDocument, Int)? in
            view.prepareScale(next) ? (view, view.renderPasses) : nil
        }
        if previous.factor != next.factor {
            resizeContent(window, state: state, from: root.bounds.size)
            root.layoutSubtreeIfNeeded()
            NotificationCenter.default.post(name: Self.didLayout, object: window)
            if state.scale.needsAnotherPass(root: root.frame.size) {
                resizeContent(window, state: state)
                root.layoutSubtreeIfNeeded()
            }
        }
        for (view, passes) in pending where view.scaledWindow === window {
            if view.isCommitted && passes == view.renderPasses { view.renderAtNewScale() }
            view.notifyThemeListeners()
        }
    }
}
