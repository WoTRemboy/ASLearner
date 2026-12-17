// Offline geometry check for the two hint positions. No session, media or participant data.
import AppKit
import WebKit

@MainActor
final class LayoutCheck: NSObject, WKNavigationDelegate {
    private let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 1024))
    var finished = false
    var passed = false

    func run() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let css = try String(contentsOf: folder.appendingPathComponent("study.css"), encoding: .utf8)
        let page = try String(contentsOf: folder.appendingPathComponent("index.html"), encoding: .utf8)
        guard let start = page.range(of: #"<div id="fixture""#),
              let end = page.range(of: "<aside>"), start.lowerBound < end.lowerBound else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let fixture = page[start.lowerBound..<end.lowerBound]
        // Render just the inert exercise card. No app scripts, camera, network or operator controls.
        view.navigationDelegate = self
        view.loadHTMLString("""
            <!doctype html><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
            <style>\(css)</style>\(fixture)
            """, baseURL: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript("""
        (() => {
          const node = id => document.getElementById(id);
          const rect = id => node(id).getBoundingClientRect();
          const fixture = node("fixture");
          const results = [];
          node("action").textContent = "Остановить";
          for (const [width, height] of [[320,568], [402,874]]) {
            for (const scale of [100, 150, 200]) {
              fixture.style.width = width + "px";
              fixture.style.height = height + "px";
              fixture.dataset.scale = scale;
              let baseline;
              for (const variant of ["A", "B"]) {
                fixture.dataset.variant = variant;
                const matches = (a,b) => Math.abs(a - b) <= 1;
                const intersects = (a,b) => a.top < b.bottom && b.top < a.bottom &&
                    a.left < b.right && b.left < a.right;
                const preview = rect("preview"), hint = rect("hint"), stop = rect("action");
                const correct = variant === "A" ? hint.top >= preview.top - 1 && matches(hint.bottom, preview.bottom)
                                               : matches(hint.top, preview.bottom);
                const geometry = ["target","sample","action","play","help"].flatMap(id => {
                  const r = rect(id);
                  return [r.x, r.y, r.width, r.height];
                });
                const stable = !baseline || geometry.every((v,i) => matches(v,baseline[i]));
                baseline = geometry;
                const reached = ["action","close","help","play"].every(id =>
                  rect(id).width >= 44 && rect(id).height >= 44);
                const fit = [fixture, node("content"), node("hint"), node("action")].every(
                  e => e.scrollWidth <= e.clientWidth + 1);
                const usable = stop.bottom <= rect("fixture").bottom + 1 &&
                  rect("target").bottom <= preview.bottom + 1 &&
                  rect("content").height > 0 && rect("content").bottom <= stop.top;
                const hands = intersects(hint,rect("target"));
                const reference = intersects(hint,rect("sample"));
                const ok = correct && stable && reached && fit && usable && !reference &&
                  (variant === "A" || !hands);
                results.push({width,scale,variant,ok,hands,reference,correct,stable,reached,fit,usable});
              }
            }
          }
          return JSON.stringify({count:results.length, failures:results.filter(r=>!r.ok),
            handOverlaps:results.filter(r=>r.hands).map(r=>[r.width,r.scale,r.variant])});
        })()
        """) { value, error in
            defer { self.finished = true }
            guard let json = value as? String,
                  let result = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
                  let failures = result["failures"] as? [Any] else {
                print(error?.localizedDescription ?? "Missing layout result")
                return
            }
            print(json)
            self.passed = failures.isEmpty && result["count"] as? Int == 12
        }
    }
}

let check = LayoutCheck()
try check.run()
let deadline = Date().addingTimeInterval(30)
while !check.finished && Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
}
exit(check.passed ? 0 : 1)
