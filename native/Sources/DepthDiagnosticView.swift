// ======================================================================
// DepthDiagnosticView.swift
// Ekran testi për thellësinë e LiDAR-it (Metal). Përdoret vetëm për diagnostikim, jo në mësime.
// ======================================================================

import SwiftUI
import ARKit
import Metal
import MetalKit
import CoreVideo

/// Standalone LiDAR depth visualizer. It deliberately does not render the virtual intersection.
struct DepthDiagnosticView: UIViewRepresentable {
    @Binding var status: String

    func makeCoordinator() -> Coordinator {
        Coordinator(status: $status)
    }

    func makeUIView(context: Context) -> MTKView {
        guard let device = MTLCreateSystemDefaultDevice() else {
            context.coordinator.publish("Metal nuk është i disponueshëm në këtë pajisje.")
            return MTKView(frame: .zero)
        }

        let view = MTKView(frame: .zero, device: device)
        view.delegate = context.coordinator
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 30
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.backgroundColor = .black

        context.coordinator.configureMetal(device: device, view: view)
        context.coordinator.startSession()
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.status = $status
    }

    static func dismantleUIView(_ uiView: MTKView, coordinator: Coordinator) {
        coordinator.stopSession()
        uiView.delegate = nil
    }

    final class Coordinator: NSObject, MTKViewDelegate, ARSessionDelegate {
        var status: Binding<String>
        private let session = ARSession()
        private let lock = NSLock()
        private var latestDepthBuffer: CVPixelBuffer?
        private var lastStatusTime = Date.distantPast

        private var commandQueue: MTLCommandQueue?
        private var pipeline: MTLRenderPipelineState?
        private var textureCache: CVMetalTextureCache?
        private var metalDevice: MTLDevice?

        init(status: Binding<String>) {
            self.status = status
            super.init()
        }

        func configureMetal(device: MTLDevice, view: MTKView) {
            metalDevice = device
            commandQueue = device.makeCommandQueue()

            var cache: CVMetalTextureCache?
            let cacheResult = CVMetalTextureCacheCreate(
                kCFAllocatorDefault,
                nil,
                device,
                nil,
                &cache
            )
            guard cacheResult == kCVReturnSuccess, let cache else {
                publish("Nuk u krijua texture cache për LiDAR depth.")
                return
            }
            textureCache = cache

            let shaderSource = """
            #include <metal_stdlib>
            using namespace metal;

            struct VertexOut {
                float4 position [[position]];
                float2 uv;
            };

            vertex VertexOut depth_vertex(uint vertexID [[vertex_id]]) {
                constexpr float2 positions[3] = {
                    float2(-1.0, -1.0),
                    float2( 3.0, -1.0),
                    float2(-1.0,  3.0)
                };
                constexpr float2 uvs[3] = {
                    float2(0.0, 1.0),
                    float2(2.0, 1.0),
                    float2(0.0, -1.0)
                };
                VertexOut out;
                out.position = float4(positions[vertexID], 0.0, 1.0);
                out.uv = uvs[vertexID];
                return out;
            }

            fragment half4 depth_fragment(
                VertexOut in [[stage_in]],
                texture2d<float, access::sample> depthTexture [[texture(0)]]
            ) {
                constexpr sampler s(address::clamp_to_edge, filter::nearest);
                float2 rotatedUV = float2(1.0 - in.uv.y, 1.0 - in.uv.x); // Keep the portrait rotation and correct the 180-degree inversion on both axes.
                float depthMeters = depthTexture.sample(s, rotatedUV).r;
                if (!isfinite(depthMeters) || depthMeters <= 0.05 || depthMeters > 8.0) {
                    return half4(0.04, 0.06, 0.08, 1.0);
                }
                float normalizedDepth = clamp((depthMeters - 0.2) / 4.8, 0.0, 1.0);
                float intensity = 1.0 - normalizedDepth;
                return half4(half(intensity), half(intensity), half(intensity), 1.0);
            }
            """

            do {
                let library = try device.makeLibrary(source: shaderSource, options: nil)
                guard let vertex = library.makeFunction(name: "depth_vertex"),
                      let fragment = library.makeFunction(name: "depth_fragment") else {
                    publish("Shader-at Metal nuk u gjetën.")
                    return
                }
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = vertex
                descriptor.fragmentFunction = fragment
                descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
                pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
                publish("Metal gati. Duke pritur hartën e thellësisë nga LiDAR.")
            } catch {
                publish("Gabim gjatë përgatitjes së Metal: \(error.localizedDescription)")
            }
        }

        func startSession() {
            guard ARWorldTrackingConfiguration.isSupported else {
                publish("ARWorldTracking nuk mbështetet në këtë pajisje.")
                return
            }

            let configuration = ARWorldTrackingConfiguration()
            if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
                configuration.frameSemantics.insert(.smoothedSceneDepth)
                publish("Kërkohet smoothedSceneDepth. Duke nisur LiDAR-in…")
            } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                configuration.frameSemantics.insert(.sceneDepth)
                publish("Kërkohet sceneDepth standard. Duke nisur LiDAR-in…")
            } else {
                publish("Kjo pajisje nuk ofron ARKit sceneDepth.")
                return
            }

            session.delegate = self
            session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        }

        func stopSession() {
            session.delegate = nil
            session.pause()
            lock.lock()
            latestDepthBuffer = nil
            lock.unlock()
        }

        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth
            guard let depthData else {
                publishThrottled("LiDAR aktiv, por kjo kornizë nuk përmban depth.")
                return
            }

            lock.lock()
            latestDepthBuffer = depthData.depthMap
            lock.unlock()

            let width = CVPixelBufferGetWidth(depthData.depthMap)
            let height = CVPixelBufferGetHeight(depthData.depthMap)
            let confidenceAvailable = depthData.confidenceMap != nil
            publishThrottled(
                "Depth LIVE · \(width)×\(height) px · confidence \(confidenceAvailable ? "OK" : "n/a") · tracking \(trackingText(frame.camera.trackingState))"
            )
        }

        func session(_ session: ARSession, didFailWithError error: Error) {
            publish("ARKit: \(error.localizedDescription)")
        }

        func sessionWasInterrupted(_ session: ARSession) {
            publish("Sesioni AR u ndërpre.")
        }

        func sessionInterruptionEnded(_ session: ARSession) {
            startSession()
        }

        func draw(in view: MTKView) {
            guard let pipeline,
                  let commandQueue,
                  let textureCache,
                  let drawable = view.currentDrawable,
                  let descriptor = view.currentRenderPassDescriptor else { return }

            lock.lock()
            let pixelBuffer = latestDepthBuffer
            lock.unlock()

            guard let pixelBuffer else {
                renderBackground(view: view, commandQueue: commandQueue)
                return
            }

            var cvTexture: CVMetalTexture?
            let result = CVMetalTextureCacheCreateTextureFromImage(
                kCFAllocatorDefault,
                textureCache,
                pixelBuffer,
                nil,
                .r32Float,
                CVPixelBufferGetWidth(pixelBuffer),
                CVPixelBufferGetHeight(pixelBuffer),
                0,
                &cvTexture
            )

            guard result == kCVReturnSuccess,
                  let cvTexture,
                  let depthTexture = CVMetalTextureGetTexture(cvTexture),
                  let commandBuffer = commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
                return
            }

            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(depthTexture, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            // Keep the Core Video texture wrapper alive until the GPU has finished sampling it.
            commandBuffer.addCompletedHandler { _ in
                _ = cvTexture
            }
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }

        private func renderBackground(view: MTKView, commandQueue: MTLCommandQueue) {
            guard let drawable = view.currentDrawable,
                  let descriptor = view.currentRenderPassDescriptor,
                  let commandBuffer = commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
            encoder.endEncoding()
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        private func trackingText(_ state: ARCamera.TrackingState) -> String {
            switch state {
            case .normal: return "normal"
            case .notAvailable: return "n/a"
            case .limited: return "limited"
            }
        }

        func publish(_ message: String) {
            DispatchQueue.main.async { [weak self] in
                self?.status.wrappedValue = message
            }
        }

        private func publishThrottled(_ message: String) {
            let now = Date()
            guard now.timeIntervalSince(lastStatusTime) >= 1.0 else { return }
            lastStatusTime = now
            publish(message)
        }
    }
}
