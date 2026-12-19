# AR Kryqëzimi Native — iOS Seminar Demo

This is the independent native iOS application built with SwiftUI, RealityKit and ARKit. The legacy Three.js web application is not used as the design or architecture basis and remains untouched.

## Implemented in the seminar branch

### Phase 1 — Native foundation
- Native SwiftUI application shell and tab navigation.
- Dedicated home, learning and progress areas.
- Persistent home XP using AppStorage.
- Separate AR laboratory and isolated LiDAR depth diagnostic screens.
- Existing stable AR placement flow retained as the seminar fallback.

### Phase 2 — Learning and test foundation
- A data-driven learning center with selectable lessons.
- Multiple-choice questions with locked answer state after submission.
- Immediate correct/incorrect feedback and explanations.
- Persistent completed-scenario IDs and correct-answer count using AppStorage.

### Phase 3 — Five Montenegro traffic scenarios
The initial educational set contains:
1. Uncontrolled intersection — priority from the right (Article 40).
2. Left turn — yield to opposing traffic going straight or right (Article 40).
3. Priority road / STOP — yielding when entering a priority road (Article 40; STOP sign compliance).
4. Pedestrian crossing — driver duties when turning across a pedestrian crossing (Article 97).
5. Traffic lights — red, green and supplementary green arrow signals (Article 143).

The learning content is based on the current Montenegrin road-safety law text reviewed for this project. The legal text and any exam-style wording must still be checked by a qualified driving instructor before being presented as official exam questions.

## Current AR limitations
- ARKit horizontal plane detection and tap-to-place tabletop intersection are retained.
- LiDAR scene reconstruction/depth can be requested on supported devices.
- RealityKit mesh occlusion remains disabled because earlier device tests produced false clipping.
- Each of the five lessons is interactive: the learner taps vehicles (and pedestrians) in the order in which they may pass. A correct tap sends that vehicle through the junction with a numbered badge; a wrong tap wobbles red and explains why; a tap that is too early (previous vehicle not yet clear) is ignored with a hint. Stars: 3 with no mistakes and no hint, minus one per mistake or hint, minimum 1. Rules/animations are verified by code reading and a Python port of the rule logic only: check them on a real iPhone.
- Vehicles and buildings use the bundled USDZ models; pedestrians are procedural figures (no rigged model yet).
- Progress is stored locally on the device; there is no account or cloud sync.

## Requirements
- iOS 17.0+ and an ARKit-capable iPhone.
- LiDAR depth features require a LiDAR-capable device such as iPhone 17 Pro Max.
- Build from Windows through the configured Codemagic macOS workflow, or with Xcode on macOS.

## Build the IPA (Windows + Codemagic + Sideloadly)
1. Push to GitHub, run the `ios-native-ipa` workflow in Codemagic.
2. Download `ARKryqezimiNative.ipa` from the build artifacts.
3. Install it with Sideloadly (Apple ID). On the iPhone enable Developer Mode (Settings > Privacy & Security) and trust the developer profile.

## Build locally on macOS

```sh
brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild -project ARKryqezimiNative.xcodeproj -scheme ARKryqezimiNative -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Seminar acceptance checklist
- [ ] Codemagic build succeeds for this exact branch and commit.
- [ ] App opens on the target iPhone without crashing.
- [ ] All five learning scenarios open and accept one answer per attempt.
- [ ] Correct/incorrect feedback and legal explanations are visible.
- [ ] Completion and answer counters survive app restart.
- [ ] AR placement, resize, rotate and reset are tested on-device.
- [ ] Camera permission and tracking recovery are tested in normal indoor lighting.

Do not merge into `main` or remove the existing web application as part of this seminar phase.
