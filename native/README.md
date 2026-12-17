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
- RealityKit scene-understanding occlusion enabled.
- More detailed procedural road markings, zebra crossings and vehicle geometry.

## Important limitations

- The sample question is a UI demonstration, not a final legal test question. Verify every traffic scenario and explanation against current Montenegrin traffic legislation before presenting it as legal guidance.
- The vehicles are still procedural prototype models. Replace them with properly licensed, optimized USDZ assets for the final visual quality milestone.
- LiDAR occlusion is configured in code but must be validated on the physical iPhone 17 Pro Max. Do not describe it as verified until a real object/hand occlusion test has passed.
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

## Occlusion implementation

- `ARWorldTrackingConfiguration.sceneReconstruction = .meshWithClassification` when supported.
- `ARWorldTrackingConfiguration.frameSemantics.insert(.smoothedSceneDepth)` when supported.
- `ARView.environment.sceneUnderstanding.options.insert(.occlusion)`.

RealityKit can use reconstructed real-world geometry to update depth so real objects in front of virtual objects hide the virtual pixels behind them. Results depend on lighting, surface texture, distance and object geometry; validate on-device.

## Next milestones

1. Run the unsigned build and fix all compiler errors.
2. Test placement, tracking stability and hand/object occlusion on iPhone 17 Pro Max.
3. Replace procedural cars with optimized, correctly licensed USDZ models.
4. Add scenario-specific road signs, signal heads and vehicle movement.
5. Port the traffic-priority logic only after checking it against official Montenegrin law.
6. Persist learning progress and add the remaining scenario flow.

Do not delete the existing web app until the native build has passed device QA.
