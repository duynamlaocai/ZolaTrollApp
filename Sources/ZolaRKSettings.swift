import Foundation
import SwiftUI

@MainActor
final class ZolaRKSettings: ObservableObject {
    @Published var antiRecallEnabled: Bool {
        didSet { UserDefaults.standard.set(antiRecallEnabled, forKey: "zrk_anti_recall") }
    }
    @Published var showMyRecall: Bool {
        didSet { UserDefaults.standard.set(showMyRecall, forKey: "zrk_show_my_recall") }
    }
    @Published var showSeconds: Bool {
        didSet { UserDefaults.standard.set(showSeconds, forKey: "zrk_show_seconds") }
    }
    @Published var hideSeenStatus: Bool {
        didSet { UserDefaults.standard.set(hideSeenStatus, forKey: "zrk_hide_seen") }
    }
    @Published var hideTypingStatus: Bool {
        didSet { UserDefaults.standard.set(hideTypingStatus, forKey: "zrk_hide_typing") }
    }
    @Published var antiPeekEnabled: Bool {
        didSet { UserDefaults.standard.set(antiPeekEnabled, forKey: "zrk_anti_peek") }
    }
    @Published var fontScale: Double {
        didSet { UserDefaults.standard.set(fontScale, forKey: "zrk_font_scale") }
    }
    /// 0 = Hệ thống, 1 = Sáng, 2 = Tối
    @Published var appearanceMode: Int {
        didSet { UserDefaults.standard.set(appearanceMode, forKey: "zrk_appearance_mode") }
    }
    /// 0 = Zalo gốc (ChatSound.wav), 1 = Hệ thống, 2 = Im lặng
    @Published var messageSoundMode: Int {
        didSet { UserDefaults.standard.set(messageSoundMode, forKey: "zrk_msg_sound") }
    }
    /// 0 = Zalo gốc (phone2.mp3), 1 = Nhạc chờ Zalo, 2 = Hệ thống, 3 = Im lặng
    @Published var callRingtoneMode: Int {
        didSet { UserDefaults.standard.set(callRingtoneMode, forKey: "zrk_call_sound") }
    }
    @Published var localNotificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(localNotificationsEnabled, forKey: "zrk_local_notif") }
    }

    init() {
        let d = UserDefaults.standard
        self.antiRecallEnabled = d.object(forKey: "zrk_anti_recall") as? Bool ?? true
        self.showMyRecall = d.object(forKey: "zrk_show_my_recall") as? Bool ?? true
        self.showSeconds = d.object(forKey: "zrk_show_seconds") as? Bool ?? false
        self.hideSeenStatus = d.object(forKey: "zrk_hide_seen") as? Bool ?? false
        self.hideTypingStatus = d.object(forKey: "zrk_hide_typing") as? Bool ?? false
        self.antiPeekEnabled = d.object(forKey: "zrk_anti_peek") as? Bool ?? false
        let scale = d.double(forKey: "zrk_font_scale")
        self.fontScale = scale > 0 ? scale : 1.0
        self.appearanceMode = d.integer(forKey: "zrk_appearance_mode")
        self.messageSoundMode = d.integer(forKey: "zrk_msg_sound")
        self.callRingtoneMode = d.integer(forKey: "zrk_call_sound")
        self.localNotificationsEnabled = d.object(forKey: "zrk_local_notif") as? Bool ?? true
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }
}
