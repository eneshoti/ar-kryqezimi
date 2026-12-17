# Metal depth-occlusion prototype

## Goal

Validate the iPhone LiDAR depth stream independently before changing the working RealityKit intersection.

## Why this is a separate prototype

The current RealityKit build intentionally has mesh occlusion disabled because reconstructed-mesh occlusion caused visible parts of the virtual intersection to disappear. The no-occlusion build is the known-good fallback.

ARKit exposes per-frame `sceneDepth` / `smoothedSceneDepth` depth maps. A Metal renderer can sample those maps, but the current RealityKit view does not automatically consume them as a per-pixel occlusion mask. Apple's scene-depth samples render the camera image and depth with a custom Metal pipeline. Therefore this prototype must first validate depth acquisition, camera/depth alignment, confidence, and temporal stability before any integration with the virtual intersection.

## Staged implementation

1. **Depth diagnostic (first):** use an ARSession with `sceneDepth` and `smoothedSceneDepth`; render a live depth visualization and expose frame availability, map dimensions, and confidence information. Do not render the intersection in this stage.
2. **Alignment validation:** compare the depth map against the camera image on-device in portrait orientation. Verify display transform, image orientation, and crop. Test a hand, a flat box, and a moving object at several distances.
3. **Occlusion mask:** implement a Metal pass that compares real depth against the virtual object's camera-space depth, rejects invalid/low-confidence samples, and applies a small configurable tolerance to reduce edge flicker.
4. **Renderer integration:** only after stages 1–3 pass, choose and implement a supported rendering path for compositing the virtual scene with the camera feed. Do not assume a RealityKit CustomMaterial can directly sample ARKit's live depth texture.
5. **Regression:** compare against the no-occlusion baseline on the same iPhone and scene. Keep the baseline available as a fallback.

## Acceptance criteria for stage 1

- App remains stable for a 2-minute session.
- Depth is available consistently in a well-lit indoor scene.
- A hand and a box appear at the correct relative depth in the visualization.
- No stale frame is shown as if it were current; missing depth is clearly indicated.
- Camera and depth visualization remain aligned while rotating the iPhone between supported orientations.
- The existing intersection screen and existing build workflow remain unchanged.

## Device test protocol

Use the iPhone 17 Pro Max. Test in a well-lit room, first with a stationary phone, then with slow movement. Hold a hand and a flat box separately in front of the camera, then move them closer and farther away. Record whether depth is stable, whether edges lag, and whether the depth image aligns with the camera image.

## Safety rule

Do not merge this branch into `main` or the active seminar-demo branch until the prototype compiles, runs on-device, and passes the acceptance criteria. The existing no-mesh-occlusion build remains the fallback.
