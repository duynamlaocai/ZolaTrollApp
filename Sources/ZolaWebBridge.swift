import Foundation
import SwiftUI
import WebKit

struct WebConversation: Identifiable, Equatable {
    let id: String
    let index: Int
    let title: String
    let avatarUrl: String
    let lastMessage: String
    let timeText: String
    let unreadCount: Int
    let isGroup: Bool
}

struct WebChatMessage: Identifiable, Equatable {
    let id: String
    let senderName: String
    let text: String
    let imageUrls: [String]
    let timeText: String
    let isSelf: Bool
}

@MainActor
final class ZaloWebBridge: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    @Published var qrImage: UIImage?
    @Published var isLoggedIn = false
    @Published var isLoadingPage = true
    @Published var currentTab: String = "priority" // "priority" | "other"
    @Published var conversations: [WebConversation] = []
    @Published var activeMessages: [WebChatMessage] = []
    @Published var activeThreadTitle: String = ""
    @Published var statusText: String = "Đang kết nối Zalo Web..."

    let webView: WKWebView

    private static let desktopUA =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let userContent = WKUserContentController()
        let script = WKUserScript(
            source: Self.bridgeJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(script)
        config.userContentController = userContent

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 768), configuration: config)
        wv.customUserAgent = Self.desktopUA
        self.webView = wv

        super.init()

        userContent.add(self, name: "zalovn")
        wv.navigationDelegate = self
        loadZaloWeb()
    }

    private var isLoggingOut = false

    func loadZaloWeb() {
        isLoadingPage = true
        statusText = "Đang tải mã QR từ Zalo Web..."
        if let url = URL(string: "https://id.zalo.me/account?continue=https%3A%2F%2Fchat.zalo.me") {
            webView.load(URLRequest(url: url))
        }
    }

    func reloadQR() {
        qrImage = nil
        loadZaloWeb()
    }

    func switchTab(_ tab: String) {
        currentTab = tab
        let js = "window.__zalovn && window.__zalovn.switchTab('\(tab)');"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func selectConversation(_ conv: WebConversation) {
        activeThreadTitle = conv.title
        let escaped = conv.title.replacingOccurrences(of: "'", with: "\\'")
        let js = "window.__zalovn && window.__zalovn.selectConv(\(conv.index), '\(escaped)');"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func sendText(_ text: String) {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
        let js = "window.__zalovn && window.__zalovn.sendText('\(escaped)');"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func startCall(isVideo: Bool) {
        let js = "window.__zalovn && window.__zalovn.startCall(\(isVideo ? "true" : "false"));"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func logout() {
        isLoggingOut = true
        isLoggedIn = false
        qrImage = nil
        conversations = []
        activeMessages = []
        webView.load(URLRequest(url: URL(string: "about:blank")!))
        let store = WKWebsiteDataStore.default()
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: records) {
                Task { @MainActor in
                    self.isLoggingOut = false
                    self.loadZaloWeb()
                }
            }
        }
    }

    // MARK: - WKNavigationDelegate

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let host = webView.url?.host ?? ""
        Task { @MainActor in
            self.isLoadingPage = false
            if host.contains("chat.zalo.me") && !self.isLoggedIn && !self.isLoggingOut {
                self.isLoggedIn = true
                self.qrImage = nil
                self.statusText = "Đã kết nối Zalo Web"
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            self.isLoadingPage = false
            self.statusText = "Lỗi tải Zalo Web: \(error.localizedDescription)"
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            self.isLoadingPage = false
            self.statusText = "Lỗi kết nối: \(error.localizedDescription)"
        }
    }

    // MARK: - WKScriptMessageHandler

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "zalovn",
              let dict = message.body as? [String: Any],
              let type = dict["type"] as? String else { return }

        Task { @MainActor in
            switch type {
            case "qr":
                if let dataUrl = dict["dataUrl"] as? String,
                   let comma = dataUrl.firstIndex(of: ",") {
                    let b64 = String(dataUrl[dataUrl.index(after: comma)...])
                    if let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                        self.qrImage = img
                        self.statusText = "Quét mã QR bằng Zalo trên máy chính (hoặc lưu ảnh để quét)"
                    }
                }
            case "loggedIn":
                if !self.isLoggedIn && !self.isLoggingOut {
                    self.isLoggedIn = true
                    self.qrImage = nil
                    self.statusText = "Đã kết nối Zalo Web"
                }
            case "conversations":
                if let items = dict["items"] as? [[String: Any]] {
                    let parsed: [WebConversation] = items.enumerated().map { idx, item in
                        WebConversation(
                            id: (item["id"] as? String) ?? "conv_\(idx)",
                            index: (item["index"] as? Int) ?? idx,
                            title: (item["title"] as? String) ?? "",
                            avatarUrl: (item["avatar"] as? String) ?? "",
                            lastMessage: (item["lastMsg"] as? String) ?? "",
                            timeText: (item["time"] as? String) ?? "",
                            unreadCount: (item["unread"] as? Int) ?? 0,
                            isGroup: (item["isGroup"] as? Bool) ?? false
                        )
                    }
                    self.conversations = parsed
                }
            case "messages":
                if let items = dict["items"] as? [[String: Any]] {
                    let parsed: [WebChatMessage] = items.enumerated().map { idx, item in
                        WebChatMessage(
                            id: (item["id"] as? String) ?? "msg_\(idx)",
                            senderName: (item["sender"] as? String) ?? "",
                            text: (item["text"] as? String) ?? "",
                            imageUrls: (item["images"] as? [String]) ?? [],
                            timeText: (item["time"] as? String) ?? "",
                            isSelf: (item["isSelf"] as? Bool) ?? false
                        )
                    }
                    self.activeMessages = parsed
                }
            case "debug":
                if self.qrImage == nil && !self.isLoggedIn,
                   let msg = dict["msg"] as? String {
                    self.statusText = msg
                }
            default:
                break
            }
        }
    }

    // MARK: - Injected JS Bridge

    private static let bridgeJS = """
    (function() {
        if (window.__zalovn) return;
        const post = (obj) => {
            try { window.webkit.messageHandlers.zalovn.postMessage(obj); } catch(e) {}
        };

        // 1. Intercept fetch & XHR for /authen/qr/generate to grab QR image immediately
        const origFetch = window.fetch;
        if (origFetch) {
            window.fetch = async function(...args) {
                const res = await origFetch.apply(this, args);
                try {
                    const url = (typeof args[0] === 'string' ? args[0] : (args[0] && args[0].url)) || '';
                    if (url.includes('qr/generate')) {
                        const clone = res.clone();
                        clone.json().then(j => {
                            const img = j && j.data && (j.data.image || j.data.qrCode || j.data.qr);
                            if (img) {
                                const dataUrl = img.startsWith('data:') ? img : ('data:image/png;base64,' + img);
                                post({ type: 'qr', dataUrl });
                            }
                        }).catch(() => {});
                    }
                } catch(e) {}
                return res;
            };
        }

        const origOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, url) {
            this.__zUrl = url || '';
            return origOpen.apply(this, arguments);
        };
        const origSend = XMLHttpRequest.prototype.send;
        XMLHttpRequest.prototype.send = function() {
            this.addEventListener('load', function() {
                try {
                    if (this.__zUrl && this.__zUrl.includes('qr/generate')) {
                        const j = JSON.parse(this.responseText);
                        const img = j && j.data && (j.data.image || j.data.qrCode || j.data.qr);
                        if (img) {
                            const dataUrl = img.startsWith('data:') ? img : ('data:image/png;base64,' + img);
                            post({ type: 'qr', dataUrl });
                        }
                    }
                } catch(e) {}
            });
            return origSend.apply(this, arguments);
        };

        function extractQR() {
            const imgs = Array.from(document.querySelectorAll('img'));
            for (const img of imgs) {
                const w = Math.max(img.naturalWidth || 0, img.width || 0);
                if (img.src && img.src.startsWith('data:image') && w >= 80) {
                    post({ type: 'qr', dataUrl: img.src });
                    return true;
                }
            }
            const canvases = Array.from(document.querySelectorAll('canvas'));
            for (const c of canvases) {
                if (c.width >= 80 && c.height >= 80) {
                    try {
                        post({ type: 'qr', dataUrl: c.toDataURL('image/png') });
                        return true;
                    } catch(e) {}
                }
            }
            const svgs = Array.from(document.querySelectorAll('.qrcode svg, [class*="qr"] svg, svg'));
            for (const svg of svgs) {
                const r = svg.getBoundingClientRect();
                if (r.width >= 80 && r.height >= 80) {
                    try {
                        const xml = new XMLSerializer().serializeToString(svg);
                        const b64 = btoa(unescape(encodeURIComponent(xml)));
                        const img = new Image();
                        img.onload = function() {
                            const c = document.createElement('canvas');
                            c.width = 256; c.height = 256;
                            const ctx = c.getContext('2d');
                            ctx.fillStyle = '#ffffff';
                            ctx.fillRect(0, 0, 256, 256);
                            ctx.drawImage(img, 0, 0, 256, 256);
                            post({ type: 'qr', dataUrl: c.toDataURL('image/png') });
                        };
                        img.src = 'data:image/svg+xml;base64,' + b64;
                        return true;
                    } catch(e) {}
                }
            }
            return false;
        }

        function scrapeConversations() {
            const nodes = Array.from(document.querySelectorAll('.conv-item, [id^="conv-"]'));
            if (!nodes.length) return;
            post({ type: 'loggedIn' });
            const items = nodes.slice(0, 60).map((el, idx) => {
                const titleEl = el.querySelector('.conv-item-title__name, .truncate, [class*="title"]');
                const msgEl = el.querySelector('.conv-item-body__main, .conv-message, [class*="message"]');
                const timeEl = el.querySelector('.conv-item-title__more, [class*="time"]');
                const avatarEl = el.querySelector('img');
                const badgeEl = el.querySelector('.conv-item-unread, [class*="unread"]');
                const unread = badgeEl ? (parseInt(badgeEl.innerText.replace(/\\D/g, ''), 10) || 1) : 0;
                const isGroup = !!el.querySelector('[class*="group"], .z-avatar--group');
                return {
                    id: el.id || ('conv_' + idx),
                    index: idx,
                    title: titleEl ? titleEl.innerText.trim() : (el.innerText.split('\\n')[0] || '').trim(),
                    avatar: avatarEl ? avatarEl.src : '',
                    lastMsg: msgEl ? msgEl.innerText.trim() : '',
                    time: timeEl ? timeEl.innerText.trim() : '',
                    unread: unread,
                    isGroup: isGroup
                };
            });
            post({ type: 'conversations', items });
        }

        function scrapeMessages() {
            const nodes = Array.from(document.querySelectorAll('.chat-item, [id^="bb_msg_"]'));
            if (!nodes.length) return;
            const items = nodes.slice(-80).map((el, idx) => {
                const isSelf = el.classList.contains('me') || el.closest('.me') !== null || !!el.querySelector('.me');
                const senderEl = el.querySelector('.message-sender-name, [class*="sender"]');
                const textEl = el.querySelector('.text, .chat-message__text, [data-component="text-message"]');
                const timeEl = el.querySelector('.card-send-time__sendTime, [class*="sendTime"]');
                const imgs = Array.from(el.querySelectorAll('img')).map(i => i.src).filter(s => s && s.startsWith('http'));
                return {
                    id: el.id || ('msg_' + idx),
                    sender: senderEl ? senderEl.innerText.trim() : '',
                    text: textEl ? textEl.innerText.trim() : '',
                    images: imgs,
                    time: timeEl ? timeEl.innerText.trim() : '',
                    isSelf: isSelf
                };
            });
            post({ type: 'messages', items });
        }

        window.__zalovn = {
            switchTab(tab) {
                const want = tab === 'other' ? 'Khác' : 'Ưu tiên';
                const tabs = Array.from(document.querySelectorAll('[role="tab"], .tab-item, div, span'));
                const target = tabs.find(el => el.innerText && el.innerText.trim() === want);
                if (target) target.click();
                setTimeout(scrapeConversations, 300);
            },
            selectConv(idx, title) {
                const nodes = Array.from(document.querySelectorAll('.conv-item, [id^="conv-"]'));
                const el = nodes.find(n => title && n.innerText && n.innerText.includes(title)) || nodes[idx];
                if (el) el.click();
                setTimeout(scrapeMessages, 400);
            },
            sendText(text) {
                const input = document.querySelector('#richInput, [contenteditable="true"]');
                if (!input) return;
                input.focus();
                document.execCommand('insertText', false, text);
                input.dispatchEvent(new InputEvent('input', { bubbles: true }));
                setTimeout(() => {
                    const btn = document.querySelector('.send-btn-chat, [data-translate-title="STR_SEND"]');
                    if (btn) btn.click();
                    else input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', keyCode: 13, bubbles: true }));
                    setTimeout(scrapeMessages, 400);
                }, 100);
            },
            startCall(isVideo) {
                const sel = isVideo
                    ? '[data-translate-title*="video" i], [title*="video" i], .fa-video'
                    : '[data-translate-title*="thoại" i], [title*="gọi" i], .fa-phone';
                const btn = document.querySelector(sel);
                if (btn) btn.click();
            }
        };

        setInterval(() => {
            if (location.hostname === 'chat.zalo.me') {
                post({ type: 'loggedIn' });
                scrapeConversations();
                scrapeMessages();
            } else if (!document.querySelector('.conv-item, [id^="conv-"]')) {
                extractQR();
            } else {
                scrapeConversations();
                scrapeMessages();
            }
        }, 1200);
    })();
    """
}

struct HiddenWebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
