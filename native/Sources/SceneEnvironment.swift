// ======================================================================
// SceneEnvironment.swift
// Ndriçimi i skenës: ditë, vrenjtur, muzg, natë (dielli, ngjyrat, dritat e rrugës).
// ======================================================================

import RealityKit
import UIKit

/// Time of day / weather. It changes on every restart so the lesson never looks the same twice.
/// An AR camera image cannot be darkened by RealityKit, so the HUD adds a tint on top of it.
enum SceneEnvironment: CaseIterable {
    case day, overcast, dusk, night

    var label: String {
        switch self {
        case .day: return "Ditë"
        case .overcast: return "Vrenjtur"
        case .dusk: return "Muzg"
        case .night: return "Natë"
        }
    }

    var symbol: String {
        switch self {
        case .day: return "sun.max.fill"
        case .overcast: return "cloud.fill"
        case .dusk: return "sunset.fill"
        case .night: return "moon.stars.fill"
        }
    }

    var sunIntensity: Float {
        switch self {
        case .day: return 2200
        case .overcast: return 1000
        case .dusk: return 650
        case .night: return 120
        }
    }

    var sunColor: UIColor {
        switch self {
        case .day: return UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1)
        case .overcast: return UIColor(red: 0.86, green: 0.90, blue: 0.96, alpha: 1)
        case .dusk: return UIColor(red: 1.0, green: 0.62, blue: 0.38, alpha: 1)
        case .night: return UIColor(red: 0.55, green: 0.65, blue: 1.0, alpha: 1)
        }
    }

    /// Lamps and headlights come on when it is dark or gloomy.
    var lightsOn: Bool { self == .dusk || self == .night }

    /// Tint laid over the camera image by the HUD (colour and strength).
    var tint: (red: Double, green: Double, blue: Double, opacity: Double) {
        switch self {
        case .day: return (0, 0, 0, 0)
        case .overcast: return (0.30, 0.34, 0.40, 0.14)
        case .dusk: return (0.45, 0.20, 0.08, 0.22)
        case .night: return (0.02, 0.04, 0.16, 0.42)
        }
    }

    func next(after previous: SceneEnvironment?) -> SceneEnvironment {
        let options = SceneEnvironment.allCases.filter { $0 != previous }
        return options.randomElement() ?? .day
    }

    func apply(to root: Entity) {
        for entity in root.allDescendants() {
            switch entity.name {
            case "Sun", "RoadSun":
                if let sun = entity as? DirectionalLight {
                    sun.light.intensity = sunIntensity
                    sun.light.color = sunColor
                }
            case "Headlight", "LampLight":
                entity.isEnabled = lightsOn
            default:
                break
            }
        }
    }
}
