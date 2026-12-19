import Foundation

public enum WatchPage {
    public static func html(_ trace: WatchTrace) -> String {
        let frames: [[Any]] = trace.frames.map { frame in
            switch frame.state {
            case .shown(let screen): [frame.at, "shown", screen.title, screen.texts, screen.buttons, screen.isBusy]
            case .busy: [frame.at, "busy"]
            case .closed: [frame.at, "close"]
            case .quit: [frame.at, "quit"]
            }
        }
        let json = (try? JSONSerialization.data(withJSONObject: frames)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return """
            <!doctype html><meta charset="utf-8"><title>Player</title>
            <body style="font: 15px sans-serif; margin: 24px">
            <div id="texts"></div><div id="buttons"></div>
            <script>
            const frames = \(json);
            const box = id => document.getElementById(id);
            const note = text => window.webkit && webkit.messageHandlers && webkit.messageHandlers.note && webkit.messageHandlers.note.postMessage(text);
            const start = Date.now();
            let next = 0;
            function sync(place, tag, items) {
              while (place.children.length > items.length) place.lastChild.remove();
              items.forEach((item, index) => {
                let element = place.children[index];
                if (!element) { element = document.createElement(tag); place.appendChild(element); }
                if (element.textContent !== item) element.textContent = item;
              });
            }
            function show(frame) {
              document.title = frame[2];
              sync(box("texts"), "p", frame[3]);
              sync(box("buttons"), "button", frame[4]);
              const busy = box("busy");
              if (frame[5] && !busy) { const bar = document.createElement("progress"); bar.id = "busy"; document.body.appendChild(bar); }
              if (!frame[5] && busy) busy.remove();
            }
            function tick() {
              while (next < frames.length && frames[next][0] * 1000 <= Date.now() - start) {
                const frame = frames[next], mark = (Date.now() / 1000).toFixed(3) + " frame " + next;
                if (frame[1] === "shown") { show(frame); note(mark); } else { note(mark); note(frame[1]); }
                next += 1;
              }
              if (next < frames.length) setTimeout(tick, Math.max(0, start + frames[next][0] * 1000 - Date.now()));
            }
            tick();
            </script>
            """
    }
}
