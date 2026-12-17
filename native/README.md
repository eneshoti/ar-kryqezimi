# AR Kryqëzimi Native — iOS Seminar Demo

This branch contains the native iPhone presentation prototype. The existing Three.js/Needle web app remains untouched on `main`.

## Current demo scope

- Native iOS app shell built with SwiftUI, RealityKit and ARKit.
- Dark, mobile-first interface with home, learning and progress sections.
- Dedicated AR laboratory screen with placement guidance and reset control.
- One interactive sample question with immediate feedback and session XP.
- ARKit horizontal plane detection and tap-to-place tabletop intersection.
- LiDAR scene reconstruction with `meshWithClassification` when supported.
- Smoothed scene depth when supported.
- RealityKit mesh occlusion intentionally disabled in the active seminar demo after false mesh clipping was observed on-device.
- More detailed procedural road markings, zebra crossings and vehicle geometry.

## Important limitations

- The sample question is a UI demonstration, not a final legal test question. Verify every traffic scenario and explanation against current Montenegrin traffic legislation before presenting it as legal guidance.
- The vehicles are still procedural prototype models. Replace them with properly licensed, optimized USDZ assets for the final visual quality milestone.
- The current seminar demo does not perform real-object occlusion. The isolated Metal depth diagnostic is an early experiment and is not yet integrated with the intersection.
- The current progress and XP are in-memory demo state and reset when the app restarts.
- This branch has not yet been confirmed by a successful Xcode/Codemagic build.

## Requirements

- iPhone/iPad with ARKit support.
- LiDAR scene reconstruction and scene depth require a LiDAR-capable device such as iPhone 17 Pro Max.
- iOS 17.0+.
- Xcode on a macOS build runner. Development can happen from Windows in VS Code.

## Build locally on macOS

Install XcodeGen, then:

```sh
brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild -project ARKryqezimiNative.xcodeproj -scheme ARKryqezimiNative -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Codemagic

The repository-root `codemagic.yaml` defines an unsigned iOS compile workflow. It checks whether the Swift source compiles; an unsigned `.app` cannot be installed directly on a physical iPhone.

Check the current Codemagic account plan and build-minute allowance in the Codemagic dashboard before relying on free build capacity. Device installation/TestFlight distribution requires valid signing configuration.

## Occlusion status and Metal diagnostic

The active seminar-demo branch intentionally leaves RealityKit mesh occlusion disabled. On the physical iPhone, the reconstructed mesh caused parts of the virtual intersection to disappear even when no real object was in front of them. The no-mesh-occlusion build is the current stable fallback.

The separate `feature/metal-depth-diagnostic` branch adds:

- `DepthDiagnosticView.swift`: a standalone ARSession + MTKView depth-map visualizer.
- `ContentView.swift`: a home-screen entry labelled “Diagnostika LiDAR · Metal”.
- `METAL_DEPTH_PLAN.md`: staged validation and acceptance criteria.

The diagnostic requests `smoothedSceneDepth` when supported, otherwise `sceneDepth`, converts the depth map to an `.r32Float` Metal texture, and displays a grayscale distance visualization. It deliberately does not display the virtual intersection and does not claim to provide occlusion.

Apple's ARKit documentation defines each depth-map value as a distance in meters and provides a confidence map. Apple's Metal point-cloud sample demonstrates converting ARKit depth buffers into Metal textures for GPU rendering:
- https://developer.apple.com/documentation/arkit/ardepthdata
- https://developer.apple.com/documentation/arkit/displaying-a-point-cloud-using-scene-depth

## Next milestones

1. Build the isolated Metal diagnostic with Codemagic and fix compiler errors.
2. Test depth availability and stability on iPhone 17 Pro Max with a hand and a flat box.
3. Validate orientation, image/depth alignment, confidence filtering and edge stability.
4. Design and test a real-depth-versus-virtual-depth occlusion mask.
5. Choose a safe rendering/compositing integration path before reconnecting the intersection.
6. Keep the no-mesh-occlusion seminar demo as a fallback until the new path passes device QA.
7. Replace procedural cars with optimized, correctly licensed USDZ models.
8. Verify every traffic scenario against official Montenegrin law.

## Next milestones

1. Run the unsigned build and fix all compiler errors.
2. Test placement, tracking stability and hand/object occlusion on iPhone 17 Pro Max.
3. Replace procedural cars with optimized, correctly licensed USDZ models.
4. Add scenario-specific road signs, signal heads and vehicle movement.
5. Port the traffic-priority logic only after checking it against official Montenegrin law.
6. Persist learning progress and add the remaining scenario flow.

Do not delete the existing web app until the native build has passed device QA.
