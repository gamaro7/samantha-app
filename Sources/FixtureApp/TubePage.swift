import AppKit
import WebKit

@MainActor
final class TubePage: NSObject, WKScriptMessageHandler, NSTextFieldDelegate {
    let page: WKWebView
    let address = NSTextField()
    var note: (String) -> Void = { _ in }
    var opened: () -> Void = {}
    private var watching = ""
    private var waiting: (order: String, volume: Int?)?
    private var shown: NSKeyValueObservation?

    init(in window: NSWindow) {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        setup.mediaTypesRequiringUserActionForPlayback = .audio
        setup.userContentController.addUserScript(WKUserScript(source: Self.watcher, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        page = WKWebView(frame: .zero, configuration: setup)
        super.init()
        setup.userContentController.add(self, name: "tube")
        page.customUserAgent = Self.safari
        page.appearance = NSAppearance(named: .aqua)
        (address.placeholderString, address.delegate) = ("Search or enter website name", self)
        address.setAccessibilityLabel("Address")
        let place = window.contentLayoutRect
        (address.frame, address.autoresizingMask) = (NSRect(x: 8, y: place.height - 32, width: place.width - 16, height: 24), [.width, .minYMargin])
        (page.frame, page.autoresizingMask) = (NSRect(x: 0, y: 0, width: place.width, height: place.height - 40), [.width, .height])
        window.contentView?.addSubview(address)
        window.contentView?.addSubview(page)
        shown = page.observe(\.url) { [weak self] page, _ in MainActor.assumeIsolated { self?.address.stringValue = page.url?.absoluteString ?? "" } }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        enter()
        return true
    }

    func enter() {
        let typed = address.stringValue.trimmingCharacters(in: .whitespaces)
        let query = typed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let place = typed.contains(".") && !typed.contains(" ") ? (typed.contains("://") ? typed : "https://" + typed) : "https://www.youtube.com/results?search_query=\(query)"
        if let url = URL(string: place) { go(to: url) }
    }

    func go(to url: URL) {
        note("youtube open \(url.absoluteString)")
        page.load(URLRequest(url: url))
        opened()
        page.window?.makeFirstResponder(page)
    }

    func told(_ order: String) {
        let words = order.split(separator: " ").map(String.init)
        if order == "clear" {
            note("told clear")
        } else if words.first == "show", words.count == 2, let file = URL(string: words[1]) {
            page.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
            note("told \(order)")
        } else if words.first == "watch", words.count >= 2 {
            (watching, waiting) = (words[1], (order, words.count == 4 && words[2] == "volume" ? Int(words[3]) : nil))
            page.load(URLRequest(url: URL(string: "https://www.youtube.com/watch?v=\(words[1])")!))
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let said = message.body as? [String: Any], let kind = said["kind"] as? String else { return }
        if let title = said["title"] as? String, !title.isEmpty { page.window?.title = title }
        let value = (said["value"] as? NSNumber)?.intValue ?? 0, isWatched = said["video"] as? String == watching
        switch kind {
        case "playable" where isWatched:
            guard let waiting else { return }
            self.waiting = nil
            let sound = waiting.volume.map { "p.unMute(); p.setVolume(\($0));" } ?? "p.mute();"
            page.evaluateJavaScript("(() => { const p = document.getElementById('movie_player'); \(sound) p.playVideo(); })()") { [weak self] _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.note("told \(waiting.order)") }
            }
        case "seek": note(isWatched ? "youtube seek \(value)" : "youtube seek in another video \(value)")
        case "volume": note("youtube volume \(value)")
        case "pause", "play", "ad", "results": note("youtube \(kind)")
        default: break
        }
    }

    private static let safari = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    private static let watcher = """
        (() => {
          const video = () => new URLSearchParams(location.search).get('v');
          const say = (kind, value) => webkit.messageHandlers.tube.postMessage({ kind, value, video: video(), title: document.title });
          let hooked = null, wasAd = false, opened = '', results = 0;
          setInterval(() => {
            const found = location.pathname === '/results' ? document.querySelectorAll('ytd-video-renderer').length : 0;
            if (found > 0 && results === 0) say('results', found);
            results = found;
          }, 50);
          setInterval(() => {
            const element = document.querySelector('video'), player = document.getElementById('movie_player');
            if (!element || !player) return;
            const isAd = player.classList.contains('ad-showing');
            if (isAd && !wasAd) say('ad', 0);
            wasAd = isAd;
            if (hooked !== element) {
              hooked = element;
              element.addEventListener('seeking', () => { if (!wasAd) say('seek', Math.round(element.currentTime)); });
              element.addEventListener('volumechange', () => { if (!wasAd) say('volume', element.muted ? 0 : Math.round(element.volume * 100)); });
              element.addEventListener('pause', () => { if (!wasAd) say('pause', 0); });
              element.addEventListener('play', () => { if (!wasAd) say('play', 0); });
            }
            if (isAd || !(element.duration > 0) || typeof player.getVideoData !== 'function' || player.getVideoData().video_id !== video()) return;
            if (opened !== location.href) {
              opened = location.href;
              const start = Math.round(player.getCurrentTime());
              if (start > 1) say('seek', start);
            }
            say('playable', 0);
          }, 300);
        })();
        """
}
