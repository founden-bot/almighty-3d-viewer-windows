import Cocoa
import StoreKit
import UniformTypeIdentifiers
import WebKit

/// The viewer at almighty.you/open in windows of its own: a model opened from Finder is handed to the page as a file it reads
/// from the disk, and what the page makes is saved where the person says. Finder's own pictures and the space-bar preview are
/// the two extensions beside this program (finder/).
let site = (ProcessInfo.processInfo.environment["ALMIGHTY3D_SITE"] ?? "https://almighty.you").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
let testing = ProcessInfo.processInfo.environment["ALMIGHTY3D_TEST"]
#if STORE
/// Built for the Mac App Store (build.sh store): Apple sells Unlimited (../../ios/Shop.swift), and the app sees only the files a
/// person points at, so a model that keeps parts beside it asks for its folder.
let appName = "Almighty 3D", calls = ProcessInfo.processInfo.environment["ALMIGHTY3D_CALLS"] ?? "AlmightyMacStore", home = "/open?app=mac-store"
#else
let appName = "Almighty 3D Viewer", calls = "AlmightyMac", home = "/open?app=mac"
#endif

final class ViewerWindow: NSWindowController, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    private let files: [URL]
    private let address: String
    private var view: WKWebView!
    private let words = NSTextField(wrappingLabelWithString: "")
    private let again = NSButton(title: "Try again", target: nil, action: nil)
    private lazy var cover = NSStackView(views: [words, again])
    /// What the page's next file question is answered with, without asking the person: the files they opened.
    private var handing: [URL]?
    private var pageUp = false, titleWatch: NSKeyValueObservation?
    private var saving: [ObjectIdentifier: URL] = [:]
    private var lastFolder: URL?
    /// Started with no file and nothing opened in it yet: a file opened now takes this window's place.
    var isEmpty: Bool { files.isEmpty && address.hasPrefix("/open") && [appName, "Almighty 3D Viewer"].contains(window?.title ?? appName) }

    init(files: [URL], address: String = home) {
        self.files = files; self.address = address; lastFolder = files.first?.deletingLastPathComponent()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = files.first?.lastPathComponent ?? appName
        window.minSize = NSSize(width: 420, height: 420); window.backgroundColor = .white; window.isReleasedWhenClosed = false; window.delegate = self; window.tabbingMode = .automatic
        window.representedURL = files.first
        window.center(); window.setFrameAutosaveName("viewer")
        if let above = NSApp.orderedWindows.first(where: { $0.windowController is ViewerWindow }) { window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: above.frame.minX + 22, y: above.frame.maxY - 22))) }

        let setup = WKWebViewConfiguration()
        setup.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15 \(calls)/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0")"
        setup.userContentController.add(Weak(self), name: "almighty")
        setup.defaultWebpagePreferences.allowsContentJavaScript = true
        view = WKWebView(frame: window.contentLayoutRect, configuration: setup)
        view.navigationDelegate = self; view.uiDelegate = self; view.allowsMagnification = false; view.allowsBackForwardNavigationGestures = false
        if testing != nil { view.isInspectable = true }
        titleWatch = view.observe(\.title) { [weak self] view, _ in
            guard let title = view.title, !title.isEmpty, self?.pageUp == true else { return }
            self?.window?.title = title.replacingOccurrences(of: " - Almighty 3D Viewer", with: "")
            #if STORE
            Rating.saw(title) { SKStoreReviewController.requestReview() }
            #endif
        }
        words.alignment = .center; words.font = .systemFont(ofSize: 14); words.textColor = .darkGray
        again.target = self; again.action = #selector(start); again.isHidden = true
        cover.orientation = .vertical; cover.spacing = 14; cover.translatesAutoresizingMaskIntoConstraints = false
        let room = NSView(); room.wantsLayer = true; room.layer?.backgroundColor = NSColor.white.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false; room.addSubview(view); room.addSubview(cover); window.contentView = room
        NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo: room.leadingAnchor), view.trailingAnchor.constraint(equalTo: room.trailingAnchor), view.topAnchor.constraint(equalTo: room.topAnchor), view.bottomAnchor.constraint(equalTo: room.bottomAnchor), cover.centerXAnchor.constraint(equalTo: room.centerXAnchor), cover.centerYAnchor.constraint(equalTo: room.centerYAnchor), cover.widthAnchor.constraint(lessThanOrEqualToConstant: 460)])
        start()
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func start() {
        words.stringValue = files.first.map { "Opening \($0.lastPathComponent)…" } ?? "Starting…"; again.isHidden = true; cover.isHidden = false; view.isHidden = true
        view.load(URLRequest(url: URL(string: site + address)!))
    }

    // MARK: the page

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == URL(string: site)?.host, let type = (message.body as? [String: Any])?["type"] as? String else { return }
        #if STORE
        switch type { case "ready": main.shop.tell(); case "buy": main.shop.buy(); case "restore": main.shop.restore(); default: break }
        if type == "ready", files.count == 1, let folder = Companions.asksFor(files[0]) {
            let panel = NSOpenPanel(); panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.directoryURL = folder; panel.prompt = "Allow"
            panel.message = "\(files[0].lastPathComponent) keeps parts of itself in files beside it, such as its textures. Choose its folder to open them with it."
            // The folder is this app's from the moment the panel's answer is read, and not before.
            return panel.beginSheetModal(for: window!) { [weak self] answer in
                let lent = answer == .OK ? panel.url : nil; _ = lent?.startAccessingSecurityScopedResource()
                if testing != nil { Test.say("LENT folder \(lent?.path ?? "none")") }
                self?.give()
            }
        }
        #endif
        if type == "ready", !files.isEmpty { give() }
    }
    private func give() {
        let files = self.files
        DispatchQueue.global(qos: .userInitiated).async {
            var beside = files.count == 1 ? Companions.of(files[0]) : []
            #if STORE
            if testing != nil { Test.say("LENT found \(beside.map(\.relative))") }
            beside = Lent.copies(of: beside)
            #endif
            let all = files.map { Companion(url: $0, relative: $0.lastPathComponent) } + beside
            DispatchQueue.main.async { self.hand(all, models: files.count) }
        }
    }

    /// The page opens a file question and this window answers it at once with the opened files, so WebKit reads them from the
    /// disk itself, however large they are.
    private func hand(_ all: [Companion], models: Int) {
        guard let json = try? JSONSerialization.data(withJSONObject: ["paths": all.map(\.relative), "models": models]), let text = String(data: json, encoding: .utf8) else { return }
        handing = all.map(\.url)
        view.evaluateJavaScript("window.almightyOpen?.(\(text)); undefined") { [weak self] _, problem in if problem != nil { self?.handing = nil } }
    }

    /// The page calls these functions its own (components/viewer-app/store-app.ts).
    func say(_ name: String, _ what: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: what), let text = String(data: json, encoding: .utf8) else { return }
        view.evaluateJavaScript("window.\(name)?.(\(text)); undefined")
    }

    func webView(_ view: WKWebView, runOpenPanelWith asked: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler done: @escaping ([URL]?) -> Void) {
        if let files = handing { handing = nil; return done(files) }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = asked.allowsMultipleSelection; panel.canChooseDirectories = asked.allowsDirectories; panel.directoryURL = lastFolder
        panel.beginSheetModal(for: window!) { [weak self] answer in if answer == .OK { self?.lastFolder = panel.urls.first?.deletingLastPathComponent() }; done(answer == .OK ? panel.urls : nil) }
    }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { up(); if let testing { Test.watch(self, view, to: testing) } }
    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) { up() }
    private func up() { pageUp = true; cover.isHidden = true; view.isHidden = false }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) {
        // A download or a link that opens elsewhere ends a navigation too, and neither is a page that failed.
        let code = (problem as NSError).code; if pageUp || code == NSURLErrorCancelled || code == 102 { return }
        words.stringValue = "The first start needs the internet, once: the viewer comes from almighty.you. Check the connection and try again."; again.isHidden = false; cover.isHidden = false; view.isHidden = true
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { pageUp = false; start() }

    // MARK: links

    private func ours(_ url: URL) -> Bool {
        if ["about", "blob", "data"].contains(url.scheme ?? "") { return true }
        #if STORE
        return url.host == URL(string: site)?.host && url.path == "/open"
        #else
        if url.host == URL(string: site)?.host { return url.path == "/open" || url.path.hasPrefix("/api/") }
        return url.host?.hasSuffix(".stripe.com") ?? false
        #endif
    }
    private func outside(_ url: URL) { if ["https", "http", "mailto"].contains(url.scheme ?? "") { NSWorkspace.shared.open(url) } }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler decide: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { return decide(.download) }
        // A link out of the viewer opens in the browser. A payment's own way (Stripe, then a bank's page) stays in the window,
        // since only there it comes back with the pass.
        if let url = action.request.url, action.navigationType == .linkActivated, action.targetFrame?.isMainFrame ?? true, view.url?.host == URL(string: site)?.host, !ours(url) { outside(url); return decide(.cancel) }
        decide(.allow)
    }
    func webView(_ view: WKWebView, decidePolicyFor answer: WKNavigationResponse, decisionHandler decide: @escaping (WKNavigationResponsePolicy) -> Void) { decide(answer.canShowMIMEType ? .allow : .download) }
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? { if let url = action.request.url { outside(url) }; return nil }

    // MARK: saving

    func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String, completionHandler done: @escaping (URL?) -> Void) {
        if let quiet = ProcessInfo.processInfo.environment["ALMIGHTY3D_SAVE"] { return done(URL(fileURLWithPath: quiet).appendingPathComponent(name)) }
        let panel = NSSavePanel(); panel.nameFieldStringValue = name; panel.directoryURL = lastFolder; panel.isExtensionHidden = false
        panel.beginSheetModal(for: window!) { [weak self] answer in
            guard answer == .OK, let url = panel.url else { return done(nil) }
            // The person has already said yes to replacing it, and WebKit writes only where nothing is.
            try? FileManager.default.removeItem(at: url)
            self?.lastFolder = url.deletingLastPathComponent(); self?.saving[ObjectIdentifier(download)] = url; done(url)
        }
    }
    func downloadDidFinish(_ download: WKDownload) { saving[ObjectIdentifier(download)] = nil }
    func download(_ download: WKDownload, didFailWithError problem: Error, resumeData: Data?) {
        guard let url = saving.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let alert = NSAlert(); alert.messageText = "\(url.lastPathComponent) could not be saved."; alert.informativeText = problem.localizedDescription; alert.beginSheetModal(for: window!)
    }

    func windowWillClose(_ notification: Notification) { view.stopLoading(); view.configuration.userContentController.removeAllScriptMessageHandlers(); (NSApp.delegate as? Main)?.closed(self) }
    @objc func reloadPage(_ sender: Any?) { pageUp ? _ = view.reload() : start() }
}

#if STORE
/// The folder a person allows is lent to this app and not to the web page's own process, which can read what the app itself keeps:
/// so what lies beside a model is handed over as copies (made in no time on the same disk), gone at the next start.
enum Lent {
    private static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("beside")
    static func clear() { try? FileManager.default.removeItem(at: folder) }
    static func copies(of beside: [Companion]) -> [Companion] {
        let here = folder.appendingPathComponent(UUID().uuidString)
        return beside.enumerated().compactMap { at, one in
            let own = here.appendingPathComponent("\(at)"), copy = own.appendingPathComponent(one.url.lastPathComponent)
            do {
                try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
                do { try FileManager.default.copyItem(at: one.url, to: copy) } catch {
                    if testing != nil { Test.say("LENT \(one.relative): \(error)") }
                    try? FileManager.default.removeItem(at: copy)
                    try Data(contentsOf: one.url).write(to: copy)
                }
                return Companion(url: copy, relative: one.relative)
            } catch {
                if testing != nil { Test.say("LENT \(one.relative), read and written: \(error)") }
                return nil
            }
        }
    }
}
#endif

/// WebKit holds a message handler for good: this one lets the window go.
private final class Weak: NSObject, WKScriptMessageHandler {
    weak var to: ViewerWindow?
    init(_ to: ViewerWindow) { self.to = to }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { to?.userContentController(controller, didReceive: message) }
}

/// The app's own test (tests/run.sh): what the page says of itself, and a picture of the window, written where it asks.
enum Test {
    static var watching = false
    /// What the shop says (the store's app alone), to whoever started the test.
    static func shop(_ said: [String: Any]) { if testing != nil { say("SHOP \(said.mapValues { String(String(describing: $0).prefix(40)) })") } }
    /// A sandboxed app writes in no folder of the test's, so what it finds goes to its output too (tests/mac-store.sh).
    static func say(_ words: String) { print(words); fflush(stdout) }
    static func watch(_ window: ViewerWindow, _ view: WKWebView, to folder: String) {
        if watching { return }; watching = true
        let began = Date(), out = URL(fileURLWithPath: folder)
        func look() {
            let script = "JSON.stringify({ state: document.querySelector('[data-app-state]')?.getAttribute('data-app-state') ?? null, result: window.result ?? null, title: document.title, worker: 'serviceWorker' in navigator, keeper: localStorage.getItem('almighty-viewer-readers') })"
            view.evaluateJavaScript(script) { answer, problem in
                let text = answer as? String ?? "{\"problem\": \"\(problem?.localizedDescription ?? "none")\"}"
                try? text.write(to: out.appendingPathComponent("page.json"), atomically: true, encoding: .utf8)
                let over = Date().timeIntervalSince(began), ready = text.contains("\"state\":\"ready\"") || text.contains("\"state\":\"error\"") || !text.contains("\"result\":null")
                if !ready && over < 90 { say("PAGE \(text)"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: look); return }
                say("PAGE \(text)")
                if let act = ProcessInfo.processInfo.environment["ALMIGHTY3D_DO"] { view.evaluateJavaScript(act + "; undefined") { _, problem in if let problem { say("DO \(problem)") } } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    view.takeSnapshot(with: nil) { image, _ in
                        if let data = image?.tiffRepresentation, let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) { try? png.write(to: out.appendingPathComponent("window.png")) }
                        try? "\(over) \(window.window?.title ?? "")".write(to: out.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
                    }
                }
            }
        }
        look()
    }
}

@MainActor final class Main: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var windows: [ViewerWindow] = []
    #if STORE
    lazy var shop = Shop { [weak self] said in self?.windows.forEach { $0.say("almightyStore", said) } }
    #endif

    func applicationWillFinishLaunching(_ notification: Notification) { NSApp.mainMenu = menu() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if STORE
        shop.begin(); Lent.clear()
        #endif
        // A file opened with the app has made its window by now.
        DispatchQueue.main.async { if self.windows.isEmpty { self.show(ViewerWindow(files: [])) } }
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows visible: Bool) -> Bool { if !visible { show(ViewerWindow(files: [])) }; return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    func application(_ app: NSApplication, open urls: [URL]) {
        #if !STORE
        for url in urls where url.scheme == "almighty3d" && url.host == "claim" {
            // The link in a pass email turns the pass on in this app, then comes back to the viewer.
            show(ViewerWindow(files: [], address: "/api/unlimited/claim?\(url.query.map { $0 + "&" } ?? "")to=app"))
        }
        #endif
        let files = urls.filter(\.isFileURL); if files.isEmpty { return }
        // Several at once: what belongs to a model (its .mtl, its textures) comes with it, so only models get windows.
        let beside: Set<String> = ["mtl", "bin", "png", "jpg", "jpeg", "tga", "bmp", "webp", "tif", "tiff"], models = files.filter { !beside.contains($0.pathExtension.lowercased()) }
        for file in (models.isEmpty ? [] : models).prefix(12) { open(file) }
    }

    private func open(_ file: URL) {
        NSDocumentController.shared.noteNewRecentDocumentURL(file)
        let empty = windows.first { $0.isEmpty }; show(ViewerWindow(files: [file])); empty?.close()
    }
    private func show(_ window: ViewerWindow) { windows.append(window); window.showWindow(nil); window.window?.makeKeyAndOrderFront(nil) }
    func closed(_ window: ViewerWindow) { windows.removeAll { $0 === window } }

    @objc func newWindow(_ sender: Any?) { show(ViewerWindow(files: [])) }
    @objc func choose(_ sender: Any?) {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = true; panel.message = "Choose a 3D file."
        if panel.runModal() == .OK { application(NSApp, open: panel.urls) }
    }
    /// The kinds of file people have a viewer for open with this one from now on. A scene of Blender or Maya, or a sliced print, keeps
    /// opening in the program it belongs to.
    @objc func openByDefault(_ sender: Any?) {
        let kinds = Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]] ?? []
        let types = kinds.filter { $0["AlmightyTakes"] as? Bool == true }.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }.compactMap { UTType($0) }
        let group = DispatchGroup(); var done = 0
        for type in types { group.enter(); NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type) { problem in DispatchQueue.main.async { if problem == nil { done += 1 }; group.leave() } } }
        group.notify(queue: .main) { let alert = NSAlert(); alert.messageText = done > 0 ? "3D files now open here with a double click." : "macOS did not allow the change."; alert.informativeText = done > 0 ? "To give one kind of file back to another app, select such a file in Finder, press Command and I, and choose the app under Open with." : "Select a 3D file in Finder, press Command and I, choose \(appName) under Open with, and click Change All."; alert.runModal() }
    }
    @objc func help(_ sender: Any?) { NSWorkspace.shared.open(URL(string: "https://almighty.you/contact")!) }
    func validateMenuItem(_ item: NSMenuItem) -> Bool { true }

    private func menu() -> NSMenu {
        func item(_ title: String, _ action: Selector?, _ key: String = "", _ also: NSEvent.ModifierFlags = .command) -> NSMenuItem { let i = NSMenuItem(title: title, action: action, keyEquivalent: key); i.keyEquivalentModifierMask = also; return i }
        func part(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem { let i = NSMenuItem(), m = NSMenu(title: title); items.forEach(m.addItem); i.submenu = m; return i }
        // The store's apps may not change what opens a file: there it is Finder's own Get Info.
        #if STORE
        let takeOver: [NSMenuItem] = []
        #else
        let takeOver = [item("Open 3D Files with This App…", #selector(openByDefault(_:))), .separator()]
        #endif
        let all = NSMenu(), recent = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: ""), recents = NSMenu(title: "Open Recent")
        recents.perform(NSSelectorFromString("_setMenuName:"), with: "NSRecentDocumentsMenu"); recents.addItem(item("Clear Menu", #selector(NSDocumentController.clearRecentDocuments(_:)))); recent.submenu = recents
        all.addItem(part(appName, [item("About \(appName)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator()] + takeOver + [item("Hide \(appName)", #selector(NSApplication.hide(_:)), "h"), item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), .separator(), item("Quit \(appName)", #selector(NSApplication.terminate(_:)), "q")]))
        all.addItem(part("File", [item("New Window", #selector(newWindow(_:)), "n"), item("Open…", #selector(choose(_:)), "o"), recent, .separator(), item("Close", #selector(NSWindow.performClose(_:)), "w")]))
        all.addItem(part("Edit", [item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "z", [.command, .shift]), .separator(), item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"), item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a")]))
        all.addItem(part("View", [item("Reload", #selector(ViewerWindow.reloadPage(_:)), "r"), item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])]))
        let window = part("Window", [item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Zoom", #selector(NSWindow.performZoom(_:)))]); all.addItem(window); NSApp.windowsMenu = window.submenu
        let help = part("Help", [item("\(appName) Help", #selector(help(_:)))]); all.addItem(help); NSApp.helpMenu = help.submenu
        return all
    }
}

let app = NSApplication.shared
let main = MainActor.assumeIsolated { Main() }
app.delegate = main
app.setActivationPolicy(.regular)
app.run()
