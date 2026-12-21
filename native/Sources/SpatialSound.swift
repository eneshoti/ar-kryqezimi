// ======================================================================
// SpatialSound.swift
// Zë 3D: tingulli luhet NGA entiteti (makina, sirena), prandaj dëgjohet nga ana ku ndodhet në hapësirë.
// ======================================================================

import Foundation
import RealityKit

/// 3D sound: the clip plays FROM an entity in the scene, so an engine on the left is heard on the left
/// and gets louder as the phone comes closer. Falls back to the flat SoundManager if a clip cannot load.
@MainActor
enum SpatialSound {
    private static var cache: [String: AudioFileResource] = [:]

    static func play(_ name: String, on entity: Entity?, gain: Double = 0) {
        guard !UserDefaults.standard.bool(forKey: "soundMuted") else { return }
        guard let entity else {
            SoundManager.shared.play(name)
            return
        }
        let resource: AudioFileResource
        if let cached = cache[name] {
            resource = cached
        } else {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds"),
                  let loaded = try? AudioFileResource.load(contentsOf: url) else {
                SoundManager.shared.play(name)
                return
            }
            cache[name] = loaded
            resource = loaded
        }
        let controller = entity.playAudio(resource)
        controller.gain = gain
    }
}
