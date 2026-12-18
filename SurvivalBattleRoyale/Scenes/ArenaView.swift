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
        private var heavyRendering = true
        var paused: Bool = false {
            didSet {
                link?.isPaused = paused
                native?.isPlaying = !paused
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
            if session.preferences.wantsUltra && heavyRendering && !ultraFailed,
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
                view.isPlaying = !paused
                view.rendersContinuously = false
                install(view, in: host)
                native = view
            }
            let fps = ultra == nil && session.preferences.highFrameRate && heavyRendering ? 60 : 30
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
            session.tick(link.timestamp)
            if link.timestamp - budgetCheck > 1 {
                budgetCheck = link.timestamp
                configure()
            }
            guard let ultra else { return }
            if ultra.draw(at: session.presentationTime) {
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
    private let inFlight = DispatchSemaphore(value: 1)
    private var renderFailed = false
    private var frameTime: TimeInterval = 0
    private var frameAccepted = false

    init?(device: MTLDevice, world: ArenaScene) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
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
    }

    func draw(at time: TimeInterval) -> Bool {
        let bounds = view.bounds.size
        guard !renderFailed, bounds.width > 0, bounds.height > 0 else { return false }
        // Lock the drawable to UHD while retaining the actual display aspect ratio.
        let aspect = bounds.width / bounds.height
        let size = CGSize(width: min(3840, (2160 * aspect).rounded()),
                          height: min(2160, (3840 / aspect).rounded()))
        if view.drawableSize != size { view.drawableSize = size }
        frameTime = time
        frameAccepted = false
        view.draw()
        return frameAccepted
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // SceneKit receives the current drawable's aspect ratio with each pass.
    }

    func draw(in view: MTKView) {
        // Skip a frame if the GPU is still busy instead of blocking touch input.
        guard inFlight.wait(timeout: .now()) == .success else {
            frameAccepted = true
            return
        }
        guard let buffer = queue.makeCommandBuffer(),
              let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else {
            inFlight.signal()
            return
        }
        let size = CGSize(width: CGFloat(drawable.texture.width), height: CGFloat(drawable.texture.height))
        renderer.render(atTime: frameTime, viewport: CGRect(origin: .zero, size: size),
                        commandBuffer: buffer, passDescriptor: pass)
        buffer.present(drawable)
        let semaphore = inFlight
        buffer.addCompletedHandler { [weak self] finished in
            semaphore.signal()
            if finished.status == .error {
                DispatchQueue.main.async { [weak self] in self?.renderFailed = true }
            }
        }
        buffer.commit()
        frameAccepted = true
    }
}
