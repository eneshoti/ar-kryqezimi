# Native 3D asset pipeline

## Current source assets

The repository's `/models` directory contains GLB files used by the legacy Three.js experience. They are source assets only; they are not currently bundled into the native iOS target.

## Important format boundary

RealityKit's documented entity loaders support USD (`.usd`, `.usda`, `.usdc`, `.usdz`) and Reality (`.reality`) files. Do not pass `.glb` files to `Entity.load` and assume they will work.

Keep the original GLB files unchanged. Convert copies to USDZ and place the converted files in `native/Resources/Models/`.

## First conversion batch

| Source GLB | Native output | Intended use |
|---|---|---|
| `kiri.glb` | `kiri.usdz` | Passenger car |
| `jeep.glb` | `jeep.usdz` | SUV |
| `tata.glb` | `tata.usdz` | Cargo truck |
| `isuzu.glb` | `isuzu.usdz` | Bus |
| `moto.glb` | `moto.usdz` | Motorcycle |
| `apartment.glb` | `apartment.usdz` | Apartment block |
| `panelki.glb` | `panelki.usdz` | Apartment block |
| `shop.glb` | `shop.usdz` | Street-level shop |
| `house.glb` | `house.usdz` | House |
| `icecream.glb` | `icecream.usdz` | Small shop |
| `stopsign.glb` | `stopsign.usdz` | STOP sign |
| `trafficlight.glb` | `trafficlight.usdz` | Traffic light |
| `tree.glb` | `tree.usdz` | Tree |
| `bench.glb` | `bench.usdz` | Street furniture |
| `streetlight.glb` | `streetlight.usdz` | Street lighting |

## Conversion and validation requirements

For every converted asset:

1. Preserve PBR materials and embed all texture dependencies in the USDZ package.
2. Apply transforms and verify the model's forward axis.
3. Set/verify real-world dimensions in metres. Do not rely on arbitrary per-model scale guesses.
4. Open the USDZ in Apple's Preview or Reality Composer Pro and inspect the rendered result.
5. Verify the package on the target iPhone before replacing the procedural fallback.
6. Keep texture sizes and polygon counts reasonable for a multi-object tabletop AR scene.

The GLB source files are not deleted or overwritten.

## Missing asset

There is no pedestrian character model documented in the current model inventory. Add a rigged humanoid USDZ asset with a compatible walk cycle, idle animation, and a clear forward direction before implementing animated pedestrian behavior. A static person mesh is not enough for the requested interactive pedestrian behavior.

## XcodeGen

The native target now includes `native/Resources` as a resource directory. Put converted files under `native/Resources/Models/`; preserve these exact base names so the native asset loader can refer to them consistently.

## Current status

This commit prepares the native resource bundle and documents the conversion contract. It does not claim that GLB assets have already been converted, loaded, or visually validated. The existing procedural scene remains the fallback until the USDZ files are present and tested.
