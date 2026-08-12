//
//  Haptics.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import CoreHaptics

enum BypassHaptic {
    private static let engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        return try? CHHapticEngine()
    }()

    static func play() {
        guard let engine else { return }

        let beats: [(offset: TimeInterval, intensity: Float)] = [
            (0.00, 1.0),
            (0.14, 0.9),
            (0.22, 0.9),
            (0.32, 1.0),
            (0.46, 1.0),
            (0.72, 1.0),
            (0.85, 1.0)
        ]

        let events = beats.map { beat in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    .init(parameterID: .hapticIntensity, value: beat.intensity),
                    .init(parameterID: .hapticSharpness, value: 0.9)
                ],
                relativeTime: beat.offset
            )
        }

        guard let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? engine.makePlayer(with: pattern),
              (try? engine.start()) != nil
        else { return }

        try? player.start(atTime: CHHapticTimeImmediate)
        engine.notifyWhenPlayersFinished { _ in .stopEngine }
    }
}

enum CountUpHaptic {
    private static let engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        return try? CHHapticEngine()
    }()

    static func play(duration: TimeInterval, steps: Int = 18) {
        guard let engine, steps > 1, duration > 0 else { return }

        var events = (0..<steps).map { step -> CHHapticEvent in
            let progress = Double(step) / Double(steps - 1)
            let eased = 1 - pow(1 - progress, 1.0 / 3.0)
            let intensity = Float(0.45 * (1 - progress) + 0.08)

            return CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity),
                    .init(parameterID: .hapticSharpness, value: 0.4)
                ],
                relativeTime: eased * duration
            )
        }

        events.append(
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    .init(parameterID: .hapticIntensity, value: 1.0),
                    .init(parameterID: .hapticSharpness, value: 0.9)
                ],
                relativeTime: duration
            )
        )

        guard let pattern = try? CHHapticPattern(events: events, parameters: []),
              let player = try? engine.makePlayer(with: pattern),
              (try? engine.start()) != nil
        else { return }

        try? player.start(atTime: CHHapticTimeImmediate)
        engine.notifyWhenPlayersFinished { _ in .stopEngine }
    }
}
