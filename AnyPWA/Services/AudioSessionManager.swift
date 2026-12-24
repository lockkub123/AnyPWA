import AVFoundation
import Foundation
import UIKit

@MainActor
final class AudioSessionManager {
    static let shared = AudioSessionManager()

    private var observers: [NSObjectProtocol] = []
    private(set) var isBackgroundAudioConfigured = false

    private init() {
        registerObservers()
    }

    func configureForBackgroundPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true, options: [])
            isBackgroundAudioConfigured = true
        } catch {
            // Retry without strict options if another system route is mid-transition
            try? session.setCategory(.playback)
            try? session.setActive(true)
        }
    }

    func keepAliveIfNeeded() {
        guard isBackgroundAudioConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        if session.category != .playback {
            try? session.setCategory(.playback, mode: .default, options: [])
        }
        try? session.setActive(true, options: [])
    }

    private func registerObservers() {
        let center = NotificationCenter.default

        let interruptionObs = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
                return
            }
            if type == .ended {
                Task { @MainActor in
                    self?.keepAliveIfNeeded()
                }
            }
        }

        let backgroundObs = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.keepAliveIfNeeded()
            }
        }

        let foregroundObs = center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.keepAliveIfNeeded()
            }
        }

        observers.append(contentsOf: [interruptionObs, backgroundObs, foregroundObs])
    }
}
