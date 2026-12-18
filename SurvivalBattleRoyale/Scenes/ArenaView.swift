import MetalKit
import SceneKit
import SwiftUI

enum ArenaQuality {
    static let ultraDevice = MTLCreateSystemDefaultDevice().flatMap { device -> MTLDevice? in
        let enoughMemory = ProcessInfo.processInfo.physicalMemory >= 3_600_000_000
        return device.supportsFamily(.apple7) && enoughMemory ? device : nil
    }

    static var allowsHeavyRendering: Bool {
        let process = ProcessInfo.processInfo
        return !process.isLowPowerModeEnabled && process.thermalState != .serious && process.thermalState != .critical
    }
}

struct ArenaView: UIViewRepresentable {
    let session: MatchSession

    func makeCoordinator() -> Coordinator { Coordinator(session: session) }

    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.isUserInteractionEnabled = false
        host.backgroundColor = .black
        context.coordinator.attach(host)
        return host
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.paused = session.paused
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator: NSObject {
        let session: MatchSession
        private weak var host: UIView?
        private var link: CADisplayLink?
        private var native: SCNView?
        private var ultra: UltraSurface?
        private var ultraFailed = false
        private var missingDrawableFrames = 0
        private var budgetCheck: CFTimeInterval = 0
        private var thermalHoldUntil: CFTimeInterval = 0
        private var heavyRendering = true
        var paused: Bool = false {
            didSet {
                link?.isPaused = paused
                native?.isPlaying = !paused
                if paused { ultra?.interrupt() }
            }
        }

        init(session: MatchSession) { self.session = session }

        func attach(_ view: UIView) {
            host = view
            let clock = CADisplayLink(target: self, selector: #selector(frame(_:)))
            link = clock
            configure()
            paused = session.paused
            clock.add(to: .main, forMode: .common)
        }

        func stop() {
            link?.invalidate()
            link = nil
            native?.isPlaying = false
            native?.scene = nil
            native = nil
            ultra = nil
        }

        private func configure() {
            guard let host else { return }
            heavyRendering = ArenaQuality.allowsHeavyRendering
            let now = CACurrentMediaTime()
            if !heavyRendering { thermalHoldUntil = now + 8 }
            if session.preferences.wantsUltra && heavyRendering && now >= thermalHoldUntil && !ultraFailed,
               let device = ArenaQuality.ultraDevice {
                if ultra == nil {
                    ultra = UltraSurface(device: device, world: session.world)
                    ultraFailed = ultra == nil
                    if let ultra {
                        native?.isPlaying = false
                        native?.scene = nil
                        native?.removeFromSuperview()
                        native = nil
                        install(ultra.view, in: host)
                    }
                }
            } else {
                ultra?.view.removeFromSuperview()
                ultra = nil
            }
            if ultra == nil && native == nil {
                let view = SCNView(frame: host.bounds, options: nil)
                view.scene = session.world.scene
                view.pointOfView = session.world.camera
                view.antialiasingMode = .multisampling2X
                session.world.prepareCombat(on: view)
                view.isPlaying = !paused
                view.rendersContinuously = false
                install(view, in: host)
                native = view
            }
            if ultra == nil { session.world.useUltraShadowBudget(nil) }
            let fps = ultra == nil && session.preferences.highFrameRate && heavyRendering ? 60 : 30
            session.world.targetFPS = fps
            if let native {
                let nativeScale = host.window?.screen.scale ?? UIScreen.main.scale
                let scale = session.world.budget.slow ? nativeScale * 0.83 : nativeScale
                if native.contentScaleFactor != scale { native.contentScaleFactor = scale }
            }
            native?.preferredFramesPerSecond = fps
            link?.preferredFramesPerSecond = fps
        }

        private func install(_ view: UIView, in host: UIView) {
            view.isUserInteractionEnabled = false
            view.frame = host.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            host.addSubview(view)
        }

        @objc private func frame(_ link: CADisplayLink) {
            if let bounds = host?.bounds, bounds.height > 0 {
                session.world.aspect = Float(bounds.width / bounds.height)
            }
            session.tick(link.timestamp)
            if link.timestamp - budgetCheck > 1 {
                budgetCheck = link.timestamp
                configure()
            }
            guard let ultra else { return }
            if ultra.isBroken {
                ultraFailed = true
                configure()
                return
            }
            if ultra.draw(at: session.presentationTime, displayedAt: link.timestamp) {
                missingDrawableFrames = 0
            } else if host?.window != nil {
                missingDrawableFrames += 1
                if missingDrawableFrames > 30 {
                    ultraFailed = true
                    configure()
                }
            }
        }
    }
}

private final class UltraSurface: NSObject, MTKViewDelegate {
    let view: MTKView
    private let renderer: SCNRenderer
    private let queue: MTLCommandQueue
    private weak var world: ArenaScene?
    private var rendering = false
    private(set) var isBroken = false
    private var budget = UltraFrameBudget()
    private var frameTime: TimeInterval = 0
    private var frameAccepted = false
    private var sampleGeneration = 0

    init?(device: MTLDevice, world: ArenaScene) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
        self.world = world
        renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = world.scene
        renderer.pointOfView = world.camera
        view = MTKView(frame: .zero, device: device)
        super.init()
        view.delegate = self
        view.autoResizeDrawable = false
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.sampleCount = 1
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = .depth32Float
        view.clearColor = MTLClearColorMake(0.025, 0.035, 0.05, 1)
        world.prepareCombat(on: renderer)
    }

    func interrupt() {
        sampleGeneration += 1
        budget.interrupt()
    }

    func draw(at time: TimeInterval, displayedAt timestamp: TimeInterval) -> Bool {
        guard !isBroken, view.window != nil else { return false }
        if world?.budget.busy == true { budget.prepareForCombat(at: timestamp) }
        if rendering {
            budget.missedFrame(at: timestamp)
            return true
        }
        let size = budget.drawable(for: view.bounds.size)
        guard size.width > 0, size.height > 0 else { return false }
        if view.drawableSize != size { view.drawableSize = size }
        world?.useUltraShadowBudget(budget.reduced)
        frameTime = time
        frameAccepted = false
        view.draw()
        return frameAccepted
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let started = CACurrentMediaTime()
        guard !rendering,
              let buffer = queue.makeCommandBuffer(),
              let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        rendering = true
        let generation = sampleGeneration
        let size = CGSize(width: CGFloat(drawable.texture.width), height: CGFloat(drawable.texture.height))
        renderer.render(atTime: frameTime, viewport: CGRect(origin: .zero, size: size),
                        commandBuffer: buffer, passDescriptor: pass)
        buffer.present(drawable)
        buffer.addCompletedHandler { [weak self] finished in
            let completed = CACurrentMediaTime()
            let gpu = max(0, finished.gpuEndTime - finished.gpuStartTime)
            let cost = max(gpu, completed - started)
            let failed = finished.status == .error
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.rendering = false
                self.isBroken = failed
                if !failed && generation == self.sampleGeneration {
                    self.budget.completed(cost: cost, at: completed)
                }
            }
        }
        buffer.commit()
        frameAccepted = true
    }
}
