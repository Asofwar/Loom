import AppKit

final class Stop: NSObject, CAAnimationDelegate {
    func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {}
}

func isOpen() -> Bool {
    CATransaction.begin()
    let layer = CALayer(), animation = CABasicAnimation(keyPath: "opacity")
    animation.duration = 1
    layer.add(animation, forKey: "probe")
    CATransaction.commit()
    return (layer.animation(forKey: "probe")?.beginTime ?? 1) == 0
}

NSApplication.shared.setActivationPolicy(.accessory)
let window = NSWindow(contentRect: CGRect(x: -12000, y: -12000, width: 300, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
window.isReleasedWhenClosed = false
let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
view.wantsLayer = true
window.contentView = view
window.orderFrontRegardless()

var seenOpen = 0
let watcher = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, true, 1_999_999) { _, _ in
    if isOpen() { seenOpen += 1 }
}
CFRunLoopAddObserver(CFRunLoopGetMain(), watcher, .commonModes)

func spin(_ seconds: Double) { autoreleasepool { _ = CFRunLoopRunInMode(.defaultMode, seconds, false) } }

func watch(_ name: String, seconds: Double = 0.6, _ change: (CALayer) -> Void, later: ((CALayer) -> Void)? = nil) {
    autoreleasepool {
        let layer = CALayer()
        layer.frame = CGRect(x: 10, y: 10, width: 50, height: 50)
        layer.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        view.layer!.addSublayer(layer)
        CATransaction.flush()
        spin(0.7)
        CATransaction.flush()
        change(layer)
        CATransaction.flush()
        seenOpen = 0
        let start = CACurrentMediaTime()
        var opened: [String] = [], ran = false
        while CACurrentMediaTime() - start < seconds {
            autoreleasepool {
                if !ran, let later, CACurrentMediaTime() - start > 0.1 {
                    ran = true
                    later(layer)
                    CATransaction.flush()
                }
                for _ in 0..<8 where CFRunLoopRunInMode(.defaultMode, 0, true) == .handledSource {}
                let open = seenOpen > 0 || isOpen()
                seenOpen = 0
                if open {
                    opened.append(String(format: "%.0f", (CACurrentMediaTime() - start) * 1000))
                    CATransaction.flush()
                }
                usleep(2000)
            }
        }
        print("\(name): opened \(opened.count) times, at ms [\(opened.joined(separator: ", "))], keys left \(layer.animationKeys() ?? [])")
        layer.removeFromSuperlayer()
        CATransaction.flush()
        spin(0.1)
    }
}

func animation(removes: Bool, delegate: Bool = false, duration: Double = 0.2) -> CABasicAnimation {
    let a = CABasicAnimation(keyPath: "opacity")
    a.fromValue = 0
    a.toValue = 1
    a.duration = duration
    a.isRemovedOnCompletion = removes
    if delegate { a.delegate = Stop() }
    return a
}

watch("nothing", { _ in })
watch("control: opacity set on the main queue after 50 ms", { layer in
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { layer.opacity = 0.5 }
})
for round in 1...2 {
    print("round \(round)")
    watch("removes itself", { $0.add(animation(removes: true), forKey: "a") })
    watch("removes itself, delegate", { $0.add(animation(removes: true, delegate: true), forKey: "a") })
    watch("stays", { $0.add(animation(removes: false), forKey: "a") })
    watch("stays, delegate", { $0.add(animation(removes: false, delegate: true), forKey: "a") })
    watch("stays, removed by hand after 100 ms", { $0.add(animation(removes: false), forKey: "a") }, later: { $0.removeAnimation(forKey: "a") })
    watch("removes itself, removed by hand after 100 ms", { $0.add(animation(removes: true), forKey: "a") }, later: { $0.removeAnimation(forKey: "a") })
    watch("removes itself, replaced after 100 ms", { $0.add(animation(removes: true), forKey: "a") }, later: { $0.add(animation(removes: true), forKey: "a") })
    watch("removes itself, layer removed after 100 ms", { $0.add(animation(removes: true), forKey: "a") }, later: { $0.removeFromSuperlayer() })
    watch("three end together", { for key in ["a", "b", "c"] { $0.add(animation(removes: true), forKey: key) } })
    watch("completion block", { layer in
        CATransaction.begin()
        CATransaction.setCompletionBlock {}
        layer.add(animation(removes: true), forKey: "a")
        CATransaction.commit()
    })
}
