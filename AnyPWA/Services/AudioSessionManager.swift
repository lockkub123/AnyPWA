import AVFoundation
import Foundation
import MediaPlayer
import UIKit

@MainActor
final class AudioSessionManager {
    static let shared = AudioSessionManager()

    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?
    var onTogglePlayPause: (() -> Void)?
    var onNextTrack: (() -> Void)?
    var onPreviousTrack: (() -> Void)?
    var onWillEnterBackground: (() -> Void)?
    var onResumeAfterInterruption: (() -> Void)?

    private var observers: [NSObjectProtocol] = []
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var remoteCommandsConfigured = false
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
            isBackgroundAudioConfigured = true
        }
        setupRemoteCommandsIfNeeded()
    }

    func keepAliveIfNeeded() {
        guard isBackgroundAudioConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        if session.category != .playback {
            try? session.setCategory(.playback, mode: .default, options: [])
        }
        try? session.setActive(true, options: [])
    }

    func updateNowPlaying(title: String, artist: String, duration: Double, elapsed: Double, isPlaying: Bool) {
        guard isBackgroundAudioConfigured else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        if !title.isEmpty {
            info[MPMediaItemPropertyTitle] = title
        }
        if !artist.isEmpty {
            info[MPMediaItemPropertyArtist] = artist
        }
        if duration.isFinite && duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if elapsed.isFinite && elapsed >= 0 {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        }
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func clearCallbacks() {
        onPlay = nil
        onPause = nil
        onTogglePlayPause = nil
        onNextTrack = nil
        onPreviousTrack = nil
        onWillEnterBackground = nil
        onResumeAfterInterruption = nil
    }

    private func setupRemoteCommandsIfNeeded() {
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.keepAliveIfNeeded()
                self?.onPlay?()
            }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.onPause?()
            }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.keepAliveIfNeeded()
                self?.onTogglePlayPause?()
            }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.keepAliveIfNeeded()
                self?.onNextTrack?()
            }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.keepAliveIfNeeded()
                self?.onPreviousTrack?()
            }
            return .success
        }
    }

    private func beginShortBackgroundTask() {
        endBackgroundTaskIfNeeded()
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "AnyPWAAudioTransition") { [weak self] in
            Task { @MainActor in
                self?.endBackgroundTaskIfNeeded()
            }
        }
        // Automatically release after 12s once background audio pipeline has stabilized
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            self?.endBackgroundTaskIfNeeded()
        }
    }

    private func endBackgroundTaskIfNeeded() {
        guard backgroundTaskID != .invalid else { return }
        let id = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(id)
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
                let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsValue).contains(.shouldResume)
                Task { @MainActor in
                    self?.keepAliveIfNeeded()
                    if shouldResume {
                        self?.onResumeAfterInterruption?()
                    }
                }
            }
        }

        let backgroundObs = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.beginShortBackgroundTask()
                self?.keepAliveIfNeeded()
                self?.onWillEnterBackground?()
            }
        }

        let foregroundObs = center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.endBackgroundTaskIfNeeded()
                self?.keepAliveIfNeeded()
            }
        }

        observers.append(contentsOf: [interruptionObs, backgroundObs, foregroundObs])
    }
}
