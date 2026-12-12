import AudioToolbox
import AVFoundation
import Foundation
import UserNotifications

@MainActor
final class ZolaSoundManager {
    static let shared = ZolaSoundManager()

    private var player: AVAudioPlayer?
    private var ringPlayer: AVAudioPlayer?

    private init() {}

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func playNewMessage(mode: Int) {
        switch mode {
        case 0: // Zalo gốc
            playBundledSound(name: "ChatSound", ext: "wav")
        case 1: // Âm hệ thống
            AudioServicesPlaySystemSound(1007)
        default:
            break
        }
    }

    func playCallRingtone(mode: Int) {
        stopCallRingtone()
        switch mode {
        case 0: // Zalo gốc
            playBundledRing(name: "phone2", ext: "mp3", loops: -1)
        case 1: // Nhạc chờ Zalo
            playBundledRing(name: "zalo_ringback", ext: "mp3", loops: -1)
        case 2: // Âm hệ thống
            AudioServicesPlaySystemSound(1005)
        default:
            break
        }
    }

    func playRingback() {
        stopCallRingtone()
        playBundledRing(name: "zalo_ringback", ext: "mp3", loops: -1)
    }

    func playHangup() {
        stopCallRingtone()
        playBundledSound(name: "ios_hangup", ext: "mp3")
    }

    func stopCallRingtone() {
        ringPlayer?.stop()
        ringPlayer = nil
    }

    func postLocalNotification(title: String, body: String, soundMode: Int) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if soundMode == 0 {
            content.sound = UNNotificationSound(named: UNNotificationSoundName("ChatSound.wav"))
        } else if soundMode == 1 {
            content.sound = .default
        }
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    private func playBundledSound(name: String, ext: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            AudioServicesPlaySystemSound(1007)
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.play()
        } catch {
            AudioServicesPlaySystemSound(1007)
        }
    }

    private func playBundledRing(name: String, ext: String, loops: Int) {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            AudioServicesPlaySystemSound(1005)
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
            ringPlayer = try AVAudioPlayer(contentsOf: url)
            ringPlayer?.numberOfLoops = loops
            ringPlayer?.play()
        } catch {
            AudioServicesPlaySystemSound(1005)
        }
    }
}
