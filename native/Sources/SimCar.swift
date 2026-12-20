import Foundation
import simd

/// Controls written by the SwiftUI cockpit and read by the physics every frame.
final class SimInputs {
    var throttle: Float = 0      // 0...1
    var brake: Float = 0         // 0...1
    var clutch = false           // true = pedal pressed (engine disconnected)
    /// -1 (full left) ... +1 (full right), from the on-screen wheel.
    var wheel: Float = 0
    var tiltSteering = false
    var leftIndicator = false
    var rightIndicator = false
    var requestedGear: Int?      // -1 = R, 0 = N, 1...5
    var startEngine = false
}

/// Car with a manual five-speed gearbox, simple but honest physics: the engine stalls if the clutch is
/// released without throttle at walking speed or in too high a gear, and gears change only with the clutch.
struct SimCar {
    // Pose
    var position = SIMD2<Float>(0, 0)
    /// 0 = north (-Z), clockwise positive.
    var heading: Float = 0
    /// m/s, negative when reversing.
    var speed: Float = 0
    var steer: Float = 0          // radians, positive = right

    // Drivetrain
    var engineOn = false
    var gear = 0                  // -1 R, 0 N, 1...5
    var rpm: Float = 0

    static let wheelBase: Float = 2.6
    static let maxSteer: Float = 0.6
    /// Top speed of each gear in m/s (key = gear: -1 is reverse).
    static let gearTop: [Int: Float] = [-1: 20 / 3.6, 1: 25 / 3.6, 2: 45 / 3.6, 3: 70 / 3.6, 4: 95 / 3.6, 5: 130 / 3.6]
    /// Below this speed the engine stalls in that gear (unless the clutch is pressed).
    static let gearMin: [Int: Float] = [-1: 0, 1: 0, 2: 7 / 3.6, 3: 18 / 3.6, 4: 32 / 3.6, 5: 45 / 3.6]
    static let gearPull: [Int: Float] = [-1: 2.0, 1: 3.0, 2: 2.3, 3: 1.6, 4: 1.1, 5: 0.8]

    var forward: SIMD2<Float> { SIMD2<Float>(sin(heading), -cos(heading)) }
    var kmh: Float { abs(speed) * 3.6 }

    enum Event { case stalled, grind, started }

    /// Advances the car by `dt` seconds. `tilt` is the phone's roll (radians) for tilt steering.
    mutating func step(dt: Float, input: SimInputs, tilt: Float) -> [Event] {
        var events: [Event] = []

        // Engine start: only in neutral or with the clutch pressed.
        if input.startEngine {
            input.startEngine = false
            if !engineOn && (gear == 0 || input.clutch) {
                engineOn = true
                events.append(.started)
            }
        }

        // Gear change needs the clutch (or a stopped engine).
        if let wanted = input.requestedGear {
            input.requestedGear = nil
            if input.clutch || !engineOn || wanted == 0 {
                gear = wanted
            } else {
                events.append(.grind)
            }
        }

        // Steering: wheel or phone roll, eased so the car does not twitch.
        let target = (input.tiltSteering ? max(-1, min(1, tilt / 0.6)) : input.wheel) * SimCar.maxSteer
        steer += (target - steer) * min(1, dt * 6)

        let engaged = engineOn && gear != 0 && !input.clutch
        var accel: Float = 0

        if engaged, let top = SimCar.gearTop[gear], let pull = SimCar.gearPull[gear], let minimum = SimCar.gearMin[gear] {
            let direction: Float = gear < 0 ? -1 : 1
            let along = speed * direction
            // Stall: too slow for the gear without throttle, or pulling away with no throttle.
            if along < minimum - 0.5 && input.throttle < 0.35 && gear > 1 {
                engineOn = false
                events.append(.stalled)
            } else if abs(speed) < 0.6 && input.throttle < 0.12 && (gear == 1 || gear == -1) && rpm < 900 {
                engineOn = false
                events.append(.stalled)
            } else {
                let room = max(0, 1 - along / top)
                accel += direction * input.throttle * pull * room
                if input.throttle < 0.05 { accel -= direction * 0.45 * (along > 0.2 ? 1 : 0) }   // engine braking
                if along > top { accel -= direction * (along - top) * 2 }                         // rev limiter
            }
        }

        // Brakes and rolling resistance always oppose the motion.
        let opposing = input.brake * 8.5 + 0.18 + 0.0009 * speed * speed
        if speed > 0 {
            speed = max(0, speed + (accel - opposing) * dt)
        } else if speed < 0 {
            speed = min(0, speed + (accel + opposing) * dt)
        } else {
            speed += accel * dt
        }

        // RPM for the gauge.
        if !engineOn {
            rpm = max(0, rpm - 3000 * dt)
        } else if engaged, let top = SimCar.gearTop[gear] {
            rpm = 850 + min(1, abs(speed) / top) * 5400
        } else {
            let free = 850 + input.throttle * 4200
            rpm += (free - rpm) * min(1, dt * 4)
        }

        // Kinematic bicycle model.
        heading += speed / SimCar.wheelBase * tan(steer) * dt
        position += forward * speed * dt
        return events
    }
}
