import WebKit
import AppKit
// Temporary: what does WKWebView tell a scheme handler about who asks?
let html = "text/html"
final class H: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
  func webView(_ v: WKWebView, start t: WKURLSchemeTask) {
    let r = t.request, o = t as! NSObject
    var who = "no _frame"
    if o.responds(to: Selector(("_frame"))), let f = o.value(forKey: "_frame") as? WKFrameInfo {
      who = "frame main=\(f.isMainFrame) origin=\(f.securityOrigin.protocol)://\(f.securityOrigin.host):\(f.securityOrigin.port) url=\(f.request.url?.absoluteString ?? "-")"
    }
    print("TASK", r.url!.absoluteString, "| main", r.mainDocumentURL?.absoluteString ?? "-", "|", who, "|", r.allHTTPHeaderFields ?? [:])
    let body = r.url!.path == "/" ? "<iframe src='http://127.0.0.1:8801/evil.html?frame'></iframe><img src='/own-img'><iframe srcdoc=\"<img src='app://localhost/own-srcdoc-img'>\"></iframe><iframe src='/own-frame'></iframe>" : "<img src='/in-own-frame'>"
    let d = body.data(using: .utf8)!
    t.didReceive(HTTPURLResponse(url: r.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": html, "Content-Length": String(d.count)])!)
    t.didReceive(d); t.didFinish()
  }
  func webView(_ v: WKWebView, stop t: WKURLSchemeTask) {}
}
let app = NSApplication.shared
let h = H()
var kept: [NSWindow] = []
func open(_ name: String, _ list: WKContentRuleList?) {
  print("== \(name)")
  let c = WKWebViewConfiguration(); c.setURLSchemeHandler(h, forURLScheme: "app"); c.websiteDataStore = .nonPersistent()
  if let l = list { c.userContentController.add(l) }
  let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
  let v = WKWebView(frame: .zero, configuration: c); w.contentView = v; w.makeKeyAndOrderFront(nil); kept.append(w)
  v.load(URLRequest(url: URL(string: "app://localhost/")!))
  DispatchQueue.main.asyncAfter(deadline: .now() + 4) { print("-- main frame is the stranger"); v.load(URLRequest(url: URL(string: "http://127.0.0.1:8801/evil.html?main")!)) }
}
func rule(_ trigger: String) -> String { "[{\"trigger\":{\"url-filter\":\"^app:\",\(trigger)},\"action\":{\"type\":\"block\"}}]" }
let tries = ["\"if-frame-url\":[\"^http\"]", "\"unless-frame-url\":[\"^app:\"]"]
open("no rules", nil)
for (i, t) in tries.enumerated() {
  DispatchQueue.main.asyncAfter(deadline: .now() + 8.0 * Double(i + 1)) {
    WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "p\(i)", encodedContentRuleList: rule(t)) { l, e in
      if let e = e { print("== \(t): does not compile: \(e)") } else { open(t, l) }
    }
  }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 26) { exit(0) }
setbuf(stdout, nil)
app.setActivationPolicy(.regular)
app.run()
