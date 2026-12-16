# AR Kryqëzimi Native (iOS)

This is the native Swift/RealityKit migration prototype. The existing Three.js/Needle Go web app remains untouched on `main`.

## First milestone

- Native iOS app shell using SwiftUI + RealityKit `ARView`.
- ARKit horizontal plane detection for tabletop placement.
- LiDAR scene reconstruction with `meshWithClassification` when supported.
- Smoothed scene depth when supported.
- RealityKit scene-understanding occlusion, so real reconstructed geometry writes to the depth buffer and hides virtual geometry behind it.
- A small procedural intersection and two placeholder vehicles to validate placement and occlusion before migrating the full asset set.

## Requirements

- iPhone/iPad with ARKit support. LiDAR scene reconstruction and scene depth require a LiDAR-capable device such as iPhone 17 Pro Max.
- iOS 17.0+.
- Xcode on the Codemagic macOS build runner. Development can happen from Windows in VS Code.

## Build locally on macOS

Install XcodeGen, then:

```sh
brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild -project ARKryqezimiNative.xcodeproj -scheme ARKryqezimiNative -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Codemagic

The repository-root `codemagic.yaml` creates the Xcode project from `project.yml` and performs an unsigned iOS compile. This verifies the native source compiles; an unsigned `.app` is not installable on a physical iPhone.

Codemagic currently provides 500 free macOS M2 build minutes/month on a personal account. The free minutes do not apply to Team accounts. Installing on a device through normal distribution/TestFlight requires Apple Developer Program membership and signing credentials.

## Occlusion implementation

- `ARWorldTrackingConfiguration.sceneReconstruction = .meshWithClassification`
- `ARWorldTrackingConfiguration.frameSemantics.insert(.smoothedSceneDepth)` when supported
- `ARView.environment.sceneUnderstanding.options.insert(.occlusion)`

RealityKit uses the reconstructed real-world mesh to update the depth buffer. Real geometry in front of a virtual car/building should hide the virtual pixels behind it. This must be validated on the actual iPhone under different lighting and surface conditions.

## Next migration steps

1. Validate LiDAR occlusion with a real hand/object crossing in front of the placed intersection.
2. Convert existing GLB assets to USDZ (RealityKit's preferred asset format) and validate scale/orientation/materials.
3. Port the 12 learning scenarios and priority logic from `js/scenarios.js` and `js/traffic-rules.js`.
4. Add realistic vehicles, road signs, signal heads and phase logic.
5. Add signed device installation/TestFlight after deciding on Apple Developer membership.

Do not delete the existing web app until the native build has passed device QA.
