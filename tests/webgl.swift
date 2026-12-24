// webgl.swift: says whether pages in an app on this Mac can draw in 3D at all, and with what. A rented Mac without a graphics
// chip says no, and the viewer's window then cannot be judged there.
import AppKit
import WebKit
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200)); view.loadHTMLString("<p>", baseURL: URL(string: "https://almighty.you"))
DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
    view.evaluateJavaScript("(() => { const g = document.createElement('canvas').getContext('webgl2'); if (!g) return 'none'; const d = g.getExtension('WEBGL_debug_renderer_info'); return g.getParameter(d ? d.UNMASKED_RENDERER_WEBGL : g.RENDERER) })()") { answer, problem in print(answer as? String ?? "\(String(describing: problem))"); exit(0) }
}
app.run()
