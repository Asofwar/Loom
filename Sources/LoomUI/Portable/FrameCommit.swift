import Foundation
import LoomCore
import LoomCoreAnimation

enum LoomFrameCommit {
    static var transaction = LoomAnimationTransaction()
    private static var scheduler = LoomFrameCommitScheduler()
    private static var retiredLayers: [AnyObject] = []
    static var shaderContentsChanged: (() -> Void)?

    static var defers: Bool { scheduler.defers }
    static var hasPending: Bool { scheduler.hasPending }
    static var queuesHostWork: Bool { scheduler.queuesHostWork(isMainThread: Thread.isMainThread) }

    static func waitsForFrame() -> Bool { defers || (!scheduler.inFrame && Thread.isMainThread && LoomFrameClock.requestFrame()) }

    static func drainInFrame() {
        guard hasPending || scheduler.pendingTimedCount > 0 else { return }
        frame(bracket: true) {}
    }

    static func beginFrames() {
        scheduler.beginFrames()
    }

    static func endFrames() {
        let result = scheduler.endFrames()
        if result.releaseRetired {
            LoomRetiredContents.releaseLater()
            let now = LoomHostClock.now
            if hasPending || result.timedWork.contains(where: { $0.due <= now }), LoomFrameClock.requestFrame() {
                scheduler.restore(result.timedWork)
            } else {
                scheduleTimedWork(result.timedWork)
            }
        }
        guard result.shouldScheduleDrain else { return }
        DispatchQueue.main.async {
            guard scheduler.finishScheduledDrain() else { return }
            drainOwnTransaction()
        }
    }

    static func deliver(refreshingShaders: Bool = false, _ action: @escaping () -> Void) {
        if scheduler.enqueueDelivery(refreshingShaders: refreshingShaders, action) { return }
        if waitsForFrame(), scheduler.enqueueDelivery(refreshingShaders: refreshingShaders, action) { return }
        LoomLayerTransaction.begin(animated: false)
        action()
        LoomLayerTransaction.commit()
        if refreshingShaders { contentsChanged() }
    }

    static func perform(_ action: @escaping () -> Void) {
        if scheduler.enqueueHostWork(isMainThread: Thread.isMainThread, action) { return }
        action()
    }

    static func retire(_ layer: AnyObject) {
        guard defers else { return }
        if retiredLayers.isEmpty {
            _ = scheduler.deferWork {
                var releasing: [AnyObject] = []
                swap(&releasing, &retiredLayers)
            }
        }
        retiredLayers.append(layer)
    }

    static func deferWork(requestsFrame: Bool = true, _ work: @escaping () -> Void) -> Bool {
        (requestsFrame ? waitsForFrame() : defers) && scheduler.deferWork(work)
    }

    static func afterAnimations(on layer: LoomAnimatedLayer, keys: [String], _ work: @escaping () -> Void) -> Bool {
        guard defers else { return false }
        return scheduler.scheduleAfterAnimations(now: LoomHostClock.now, tracks: layer.timingTracks(for: keys), work)
    }

    static var timesAnimations: Bool { defers || (Thread.isMainThread && LoomFrameClock.canRequestFrame) }

    static func schedule(at due: Double, _ work: @escaping () -> Void) {
        if !scheduler.schedule(at: due, work) { scheduleTimedWork([LoomFrameCommitScheduler.TimedWork(due: due, work: work)]) }
    }

    static func animate(_ layers: [LoomAnimatedLayer], keys: [String], then finish: @escaping () -> Void, _ add: () -> Void) {
        let timed = timesAnimations
        LoomLayerTransaction.begin()
        if !timed { LoomLayerTransaction.onCompletion { if !inNextFrame(finish) { finish() } } }
        add()
        if timed { finishInFrame(layers, keys: keys, finish) }
        LoomLayerTransaction.commit()
    }

    private static func finishInFrame(_ layers: [LoomAnimatedLayer], keys: [String], _ finish: @escaping () -> Void) {
        let now = LoomHostClock.now
        let due = layers.flatMap { $0.timingTracks(for: keys) }.compactMap { $0.end(startingAt: now) }.max() ?? now
        schedule(at: due) {
            let now = LoomHostClock.now
            guard layers.contains(where: { $0.timingTracks(for: keys).contains { $0.isRunning(at: now) } }) else { return finish() }
            finishInFrame(layers, keys: keys, finish)
        }
    }

    static func inNextFrame(_ work: @escaping () -> Void) -> Bool {
        guard waitsForFrame() else { return false }
        return scheduler.scheduleInNextFrame(now: LoomHostClock.now, work)
    }

    static func runDueWork() {
        for work in scheduler.takeDueWork(now: LoomHostClock.now) { work() }
    }

    private static func scheduleTimedWork(_ pending: [LoomFrameCommitScheduler.TimedWork]) {
        for item in pending {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, item.due - LoomHostClock.now)) {
                if !inNextFrame(item.work) { item.work() }
            }
        }
    }

    static func frame(bracket: Bool = false, drains: Bool = true, _ step: () -> Void) {
        let decision = scheduler.enterFrame(bracket: bracket, drains: drains)
        defer { scheduler.exitFrame() }
        switch decision {
        case .nested:
            step()
        case let .topLevel(shouldBracket):
            LoomRetiredContents.release()
            LoomLayerTransaction.joinRunLoopCommit()
            guard shouldBracket else {
                step()
                return
            }
            LoomLayerTransaction.begin()
            drain()
            step()
            LoomLayerTransaction.commit()
        }
    }

    static func tick(active: Bool, _ step: () -> Void) {
        defer { scheduler.finishTick() }
        if scheduler.shouldBracketTick(active: active) {
            frame(bracket: true, step)
        } else {
            step()
        }
    }

    private static func drainOwnTransaction() {
        guard hasPending else { return }
        LoomLayerTransaction.begin()
        drain()
        LoomLayerTransaction.commit()
    }

    private static func drain() {
        runDueWork()
        for work in scheduler.takeFrameWork() { work() }
        for work in scheduler.takeHostWork() { work() }
        let batch = scheduler.takeDeliveries()
        guard !batch.deliveries.isEmpty else { return }
        LoomLayerTransaction.begin(animated: false)
        for action in batch.deliveries { action() }
        LoomLayerTransaction.commit()
        if batch.refreshesShaders { contentsChanged() }
    }

    private static func contentsChanged() {
        shaderContentsChanged?()
        LoomPanelContents.contentsChanged()
    }
}

enum LoomRetiredContents {
    private static var retired: [Any] = []
    private static var hopScheduled = false
    private static let queue = DispatchQueue(label: "loom.retired-contents", qos: .userInteractive)

    static func retire(_ contents: Any?) {
        guard LoomFrameCommit.defers, let old = contents else { return }
        retired.append(old)
    }

    static func releaseLater() {
        guard !retired.isEmpty, !hopScheduled else { return }
        hopScheduled = true
        DispatchQueue.main.async {
            hopScheduled = false
            release()
        }
    }

    static func release() {
        guard !retired.isEmpty else { return }
        var taken: [Any] = []
        swap(&taken, &retired)
        queue.async { withExtendedLifetime(taken) {} }
    }
}
