// ======================================================================
// SimCar.swift
// Fizika e makinës në simulator: timoni, gazi, frena, marshet (automatik, manual i lehtë, manual real).
// step(dt:) llogarit një hap kohe (rreth 1/60 s): përshpejtimi sipas marshit, fikja e motorit në manual,
// dhe lëvizja me modelin "biçikletë" (rrotat e para kthehen, makina rrotullohet rreth boshtit të pasmë).
// ======================================================================

import Foundation
import simd

/// How the gears are handled.
enum Transmission: String, CaseIterable {
    case automatic = "Automatik"     // R / N / D, no clutch, never stalls
    case assisted = "Manual i lehtë" // gears 1–5 without clutch, the engine never stalls
    case manual = "Manual real"      // clutch needed to change gear, the engine can stall
}

/// Controls written by the SwiftUI cockpit and read by the physics every frame.
final class SimInputs {
    var transmission: Transmission = .automatic
    var throttle: Float = 0      // 0...1
    var brake: Float = 0         // 0...1
    var clutch = false           // true = pedal pressed (engine disconnected); manual only
    /// -1 (full left) ... +1 (full right), from the on-screen wheel.
    var wheel: Float = 0
    var tiltSteering = false
    var leftIndicator = false
    var rightIndicator = false
    /// -1 = R, 0 = N, 1...5 (in automatic 1 means D).
    var requestedGear: Int?
    var startEngine = false
    /// Gently keeps the car in its lane while the wheel is not touched.
    var laneAssist = true
}

/// Car physics with three gearbox modes. Honest but forgiving: the default is automatic, the
/// "real" manual mode keeps clutch rules and stalls for students who practise for the manual exam.
struct SimCar {
    var position = SIMD2<Float>(0, 0)
    /// 0 = north (-Z), clockwise positive.
    var heading: Float = 0
    /// m/s, negative when reversing.
    var speed: Float = 0
    var steer: Float = 0          // radians, positive = right

    var engineOn = false
    /// Selected position: -1 R, 0 N, 1...5 (automatic: 1 = D).
    var gear = 0
    /// Gear actually engaged (automatic picks it from the speed).
    var actualGear = 0
    var rpm: Float = 0

    static let wheelBase: Float = 2.6
    static let maxSteer: Float = 0.6
    /// Top speed of each gear in m/s (key = gear, -1 is reverse).
    static let gearTop: [Int: Float] = [-1: 20 / 3.6, 1: 25 / 3.6, 2: 45 / 3.6, 3: 70 / 3.6, 4: 95 / 3.6, 5: 130 / 3.6]
    /// Below this speed the engine stalls in that gear in the real manual mode.
    static let gearMin: [Int: Float] = [-1: 0, 1: 0, 2: 7 / 3.6, 3: 18 / 3.6, 4: 32 / 3.6, 5: 45 / 3.6]
    static let gearPull: [Int: Float] = [-1: 2.0, 1: 3.0, 2: 2.3, 3: 1.6, 4: 1.1, 5: 0.8]

    var forward: SIMD2<Float> { SIMD2<Float>(sin(heading), -cos(heading)) }
    var kmh: Float { abs(speed) * 3.6 }

    enum Event { case stalled, grind, started, needFirstGear }

    /// Automatic: gear for the current speed.
    private static func autoGear(for kmh: Float) -> Int {
        switch kmh {
        case ..<18: return 1
        case ..<35: return 2
        case ..<55: return 3
        case ..<78: return 4
        default: return 5
        }
    }

    /// Gear suggestion for the manual modes ("Ndërro lart/poshtë"), or nil.
    func suggestion(_ mode: Transmission) -> String? {
        guard mode != .automatic, engineOn else { return nil }
        if gear >= 2 && kmh < 4 { return "Fillo me marshin 1" }
        if gear >= 1 && gear < 5 && rpm > 4700 { return "Ndërro lart në \(gear + 1)" }
        if gear > 1 && rpm < 1300 && kmh > 4 { return "Ndërro poshtë në \(gear - 1)" }
        return nil
    }

    // SHPJEGIM: një hap fizike. Kthen ngjarje (motori u fik, marsh pa friksion) që SimEngine i kthen në gabime.
    mutating func step(dt: Float, input: SimInputs, tilt: Float) -> [Event] {
        var events: [Event] = []
        let mode = input.transmission

        if input.startEngine {
            input.startEngine = false
            if !engineOn && (mode != .manual || gear == 0 || input.clutch) {
                engineOn = true
                events.append(.started)
            }
        }

        if let wanted = input.requestedGear {
            input.requestedGear = nil
            if mode == .manual && engineOn && wanted != 0 && !input.clutch {
                events.append(.grind)
            } else {
                gear = mode == .automatic ? max(-1, min(1, wanted)) : wanted
            }
        }

        let target = (input.tiltSteering ? max(-1, min(1, tilt / 0.5)) : input.wheel) * SimCar.maxSteer
        steer += (target - steer) * min(1, dt * 6)

        // Which gear is really engaged.
        actualGear = gear
        if mode == .automatic && gear == 1 { actualGear = SimCar.autoGear(for: kmh) }
        let clutchIn = mode == .manual && input.clutch
        let engaged = engineOn && actualGear != 0 && !clutchIn

        var accel: Float = 0
        if engaged, let top = SimCar.gearTop[actualGear], let pull = SimCar.gearPull[actualGear],
           let minimum = SimCar.gearMin[actualGear] {
            let direction: Float = actualGear < 0 ? -1 : 1
            let along = speed * direction
            var lugging: Float = 1
            if mode == .manual {
                if along < minimum - 0.5 && input.throttle < 0.35 && actualGear > 1 {
                    engineOn = false
                    events.append(.stalled)
                } else if abs(speed) < 0.6 && input.throttle < 0.12 && abs(actualGear) == 1 && rpm < 900 {
                    engineOn = false
                    events.append(.stalled)
                }
            } else if mode == .assisted && along < minimum {
                // Too high a gear for this speed: the car barely pulls, but never stalls.
                lugging = actualGear >= 3 ? 0.15 : 0.45
                if abs(speed) < 0.5 && actualGear >= 2 && input.throttle > 0.3 { events.append(.needFirstGear) }
            }
            if engineOn {
                let room = max(0, 1 - along / top)
                accel += direction * input.throttle * pull * room * lugging
                if input.throttle < 0.05 && along > 0.2 { accel -= direction * 0.45 }   // engine braking
                if along > top { accel -= direction * (along - top) * 2 }                 // rev limiter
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

        if !engineOn {
            rpm = max(0, rpm - 3000 * dt)
        } else if engaged, let top = SimCar.gearTop[actualGear] {
            rpm = 850 + min(1, abs(speed) / top) * 5400
        } else {
            let free = 850 + input.throttle * 4200
            rpm += (free - rpm) * min(1, dt * 4)
        }

        heading += speed / SimCar.wheelBase * tan(steer) * dt
        position += forward * speed * dt
        return events
    }
}
