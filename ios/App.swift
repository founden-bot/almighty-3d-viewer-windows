import PhotosUI
import QuickLook
import QuickLookThumbnailing
import StoreKit
import UIKit
import WebKit

/// The viewer at almighty.you/open on an iPhone or iPad: a model opened from Files, Mail or another app is handed to the page as
/// a file it reads on the device, what the page makes goes to the share sheet, a model stands in the room through Apple's own AR
/// view, and Unlimited is bought through Apple (Shop.swift). The pictures in Files and the preview there are the two
/// extensions beside this program (look/).
#if targetEnvironment(simulator)
let settings = ProcessInfo.processInfo.environment
#else
/// A test's settings are read in the simulator alone.
let settings: [String: String] = [:]
#endif
let site = settings["ALMIGHTY3D_SITE"] ?? "https://almighty.you"
let testing = settings["ALMIGHTY3D_TEST"]

@main final class Main: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let how = UISceneConfiguration(name: nil, sessionRole: session.role); how.delegateClass = Scene.self; return how
    }
}

final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let viewer = Viewer()
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene); window.rootViewController = viewer; window.overrideUserInterfaceStyle = .light; window.makeKeyAndVisible(); self.window = window
        viewer.open(options.urlContexts.map(\.url))
        if let test = settings["ALMIGHTY3D_OPEN"] { viewer.open(test.split(separator: "|").map { URL(fileURLWithPath: String($0)) }) }
    }
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { viewer.open(contexts.map(\.url)) }
}

final class Viewer: UIViewController, UIAdaptivePresentationControllerDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate, UIDocumentPickerDelegate, PHPickerViewControllerDelegate, QLPreviewControllerDataSource {
    private var view_: WKWebView!
    private let words = UILabel(), again = UIButton(configuration: .filled()), wheel = UIActivityIndicatorView(style: .medium)
    private lazy var cover = UIStackView(arrangedSubviews: [wheel, words, again])
    private lazy var shop = Shop { [weak self] said in self?.say("almightyStore", said) }
    /// Files that wait for the page, and what its next file question is answered with, without asking the person.
    private var waiting: [URL] = [], handing: [URL]?
    private var pageUp = false, listening = false, titles: NSKeyValueObservation?
    private var choosing: (([URL]?) -> Void)?
    /// The page's next file question is for a picture: it is answered from Photos, which shows only what the person picks.
    private var forPicture = false
    /// The next file the page saves stands in the person's room.
    private var forRoom = false, room: URL?
    private var saving: [ObjectIdentifier: (at: URL, room: Bool)] = [:]

    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .white
        let setup = WKWebViewConfiguration(); let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        setup.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1 AlmightyIOS/\(version)"
        setup.userContentController.add(Weak(self), name: "almighty")
        // Two fingers move the model, never the page.
        setup.userContentController.addUserScript(WKUserScript(source: "document.querySelector('meta[name=viewport]')?.setAttribute('content', 'width=device-width, initial-scale=1, maximum-scale=1, viewport-fit=cover')", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        // In a test, a worker that stops says where, in the page's own list of problems.
        if testing != nil { setup.userContentController.addUserScript(WKUserScript(source: "window.problems = []; window.Worker = class extends Worker { constructor(at, how) { super(at, how); this.addEventListener('error', (e) => window.problems.push([at, e.message, e.filename, e.lineno].join(' '))) } }", injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
        setup.allowsInlineMediaPlayback = true
        // The site is the app's own (WKAppBoundDomains), so its keeper (open-sw.js) may keep the viewer on the device for a start without internet.
        setup.limitsNavigationsToAppBoundDomains = site == "https://almighty.you"
        view_ = WKWebView(frame: .zero, configuration: setup); view_.navigationDelegate = self; view_.uiDelegate = self; view_.allowsLinkPreview = false; view_.scrollView.contentInsetAdjustmentBehavior = .never; view_.scrollView.alwaysBounceVertical = false
        if testing != nil { view_.isInspectable = true }
        words.numberOfLines = 0; words.textAlignment = .center; words.font = .preferredFont(forTextStyle: .body); words.textColor = .darkGray; words.adjustsFontForContentSizeCategory = true
        again.configuration?.title = String(localized: "Try again"); again.configuration?.baseBackgroundColor = .black; again.addAction(UIAction { [weak self] _ in self?.start() }, for: .touchUpInside)
        cover.axis = .vertical; cover.spacing = 16; cover.alignment = .center
        for part in [view_, cover] as [UIView] { part.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(part) }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([view_.topAnchor.constraint(equalTo: safe.topAnchor), view_.leadingAnchor.constraint(equalTo: safe.leadingAnchor), view_.trailingAnchor.constraint(equalTo: safe.trailingAnchor), view_.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            cover.centerXAnchor.constraint(equalTo: safe.centerXAnchor), cover.centerYAnchor.constraint(equalTo: safe.centerYAnchor), cover.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, constant: -48)])
        titles = view_.observe(\.title) { [weak self] page, _ in
            Rating.saw(page.title ?? "") { if let scene = self?.view.window?.windowScene, self?.presentedViewController == nil { AppStore.requestReview(in: scene) } }
        }
        shop.begin(); start()
        if let testing, let files = settings["ALMIGHTY3D_PICTURES"] { Test.pictures(of: files.split(separator: "|").map { URL(fileURLWithPath: String($0)) }, to: testing) }
        if testing != nil, let look = settings["ALMIGHTY3D_LOOK"] { room = URL(fileURLWithPath: look); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { let show = QLPreviewController(); show.dataSource = self; self.present(show, animated: false) } }
    }

    private func start() {
        words.text = nil; wheel.startAnimating(); again.isHidden = true; cover.isHidden = false; view_.isHidden = true; listening = false
        view_.load(URLRequest(url: URL(string: site + "/open?app=ios")!))
    }
    private func up() { pageUp = true; cover.isHidden = true; view_.isHidden = false }
    private func missing() {
        pageUp = false; words.text = String(localized: "The first start needs the internet, because the viewer comes from almighty.you. Check your connection and try again."); wheel.stopAnimating(); again.isHidden = false; cover.isHidden = false; view_.isHidden = true
    }

    // MARK: files

    /// Kept as copies of our own: another app's file is only lent, and may still have to come from iCloud.
    func open(_ urls: [URL]) {
        let files = urls.filter(\.isFileURL); if files.isEmpty { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("opened/\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let mine: [URL] = files.compactMap { file in
                let lent = file.startAccessingSecurityScopedResource(); defer { if lent { file.stopAccessingSecurityScopedResource() } }
                let copy = folder.appendingPathComponent(file.lastPathComponent); var made = false
                NSFileCoordinator().coordinate(readingItemAt: file, options: .withoutChanges, error: nil) { made = (try? FileManager.default.copyItem(at: $0, to: copy)) != nil }
                return made ? copy : nil
            }
            DispatchQueue.main.async { if mine.isEmpty { self.tell("This file could not be opened.", "Save it to Files first, then open it from there.") } else { self.waiting = mine; self.hand() } }
        }
    }
    private func hand() {
        guard listening, !waiting.isEmpty else { return }
        handing = waiting; let paths = waiting.map(\.lastPathComponent); waiting = []
        Test.note("hands \(paths)"); dismiss(animated: false); say("almightyOpen", ["paths": paths, "models": 1])
    }
    /// The page calls these functions its own (components/viewer-app/ViewerApp.tsx, store-app.ts).
    private func say(_ name: String, _ what: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: what), let text = String(data: json, encoding: .utf8) else { return }
        view_.evaluateJavaScript("window.\(name)?.(\(text)); undefined") { _, problem in if let problem { Test.note("\(name): \(problem)") } }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == URL(string: site)?.host, let type = (message.body as? [String: Any])?["type"] as? String else { return }
        Test.note("page says \(type)")
        switch type {
        case "ready": listening = true; hand(); shop.tell()
        case "buy": shop.buy((message.body as? [String: Any])?["product"] as? String)
        case "finish": if let purchase = (message.body as? [String: Any])?["id"] as? String { shop.made(purchase) }
        case "picture": forPicture = true
        case "restore": shop.restore()
        case "room": forRoom = true
        default: break
        }
    }

    func webView(_ view: WKWebView, runOpenPanelWith asked: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler done: @escaping ([URL]?) -> Void) {
        Test.note("asks for files, answered: \(handing != nil)")
        if let files = handing { handing = nil; return done(files) }
        if forPicture {
            forPicture = false; if let test = settings["ALMIGHTY3D_PICK"], let one = NSItemProvider(contentsOf: URL(fileURLWithPath: test)) { return lend(one, to: done) }
            var asked = PHPickerConfiguration(); asked.filter = .images; asked.preferredAssetRepresentationMode = .compatible
            let photos = PHPickerViewController(configuration: asked); photos.delegate = self; choosing = done; photos.presentationController?.delegate = self; return present(photos, animated: true)
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true); picker.allowsMultipleSelection = asked.allowsMultipleSelection; picker.delegate = self; choosing = done; present(picker, animated: true)
    }
    func documentPicker(_ picker: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { choosing?(urls); choosing = nil }
    func documentPickerWasCancelled(_ picker: UIDocumentPickerViewController) { choosing?(nil); choosing = nil }

    func picker(_ picker: PHPickerViewController, didFinishPicking picked: [PHPickerResult]) {
        picker.dismiss(animated: true); let done = choosing; choosing = nil
        guard let one = picked.first?.itemProvider, one.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { done?(nil); return }
        lend(one, to: done)
    }
    private func lend(_ one: NSItemProvider, to done: (([URL]?) -> Void)?) {
        one.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { lent, _ in
            // Photos takes its file back when this ends: the page gets a copy of our own.
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picked/\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = lent.map { folder.appendingPathComponent($0.lastPathComponent) }
            let made = lent.flatMap { from in copy.map { (try? FileManager.default.copyItem(at: from, to: $0)) != nil } } ?? false
            DispatchQueue.main.async { done?(made ? copy.map { [$0] } : nil); if !made { self.tell("This picture could not be opened.", "Choose another one, or save it to Photos again.") } }
        }
    }
    /// Swiped away: the page's question still needs its answer, or it can never ask again.
    func presentationControllerDidDismiss(_ presented: UIPresentationController) { choosing?(nil); choosing = nil }

    // MARK: the page

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) { Test.note("page arrives"); up() }
    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { up(); if let testing { Test.watch(view, to: testing) } }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) {
        // A download or a link that opens elsewhere ends a navigation too, and neither is a page that failed.
        let code = (problem as NSError).code; if pageUp || code == NSURLErrorCancelled || code == 102 { return }; missing()
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { pageUp = false; start(); tell("This model needs more memory than the device has free.", "Close other apps, or open a smaller file.") }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler decide: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { return decide(.download) }
        guard let url = action.request.url else { return decide(.cancel) }
        let ours = ["about", "blob", "data"].contains(url.scheme ?? "") || (url.host == URL(string: site)?.host && url.path == "/open")
        if !ours, action.targetFrame?.isMainFrame ?? true { UIApplication.shared.open(url); return decide(.cancel) }
        decide(.allow)
    }
    func webView(_ view: WKWebView, decidePolicyFor answer: WKNavigationResponse, decisionHandler decide: @escaping (WKNavigationResponsePolicy) -> Void) {
        if answer.isForMainFrame, let status = (answer.response as? HTTPURLResponse)?.statusCode, status >= 500 { decide(.cancel); return missing() }
        decide(answer.canShowMIMEType ? .allow : .download)
    }
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? { if let url = action.request.url { UIApplication.shared.open(url) }; return nil }

    // MARK: what the page makes

    func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String, completionHandler done: @escaping (URL?) -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("made/\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let at = folder.appendingPathComponent(name); saving[ObjectIdentifier(download)] = (at, forRoom); forRoom = false; done(at)
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let made = saving.removeValue(forKey: ObjectIdentifier(download)) else { return }
        if let testing { try? made.at.lastPathComponent.write(toFile: testing + (made.room ? "/room.txt" : "/made.txt"), atomically: true, encoding: .utf8); try? FileManager.default.copyItem(atPath: made.at.path, toPath: testing + "/" + made.at.lastPathComponent) }
        if made.room { room = made.at; let show = QLPreviewController(); show.dataSource = self; return present(show, animated: true) }
        let share = UIActivityViewController(activityItems: [made.at], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = view; share.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0); share.popoverPresentationController?.permittedArrowDirections = []
        share.completionWithItemsHandler = { [weak self] _, kept, _, _ in if kept { self?.kept() } }
        present(share, animated: true)
    }
    func download(_ download: WKDownload, didFailWithError problem: Error, resumeData: Data?) { saving[ObjectIdentifier(download)] = nil; tell("The file could not be made.", problem.localizedDescription) }
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { room == nil ? 0 : 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { room! as NSURL }

    /// Somebody who has kept three files knows whether the app is any good: Apple decides whether its question shows.
    private func kept() {
        let count = UserDefaults.standard.integer(forKey: "kept") + 1; UserDefaults.standard.set(count, forKey: "kept")
        if count == 3, let scene = view.window?.windowScene { AppStore.requestReview(in: scene) }
    }
    /// Both in the device's language where ios/Words has it.
    private func tell(_ title: String, _ more: String) { let title = NSLocalizedString(title, comment: ""), more = NSLocalizedString(more, comment: ""); let alert = UIAlertController(title: title, message: more, preferredStyle: .alert); alert.addAction(UIAlertAction(title: "OK", style: .default)); (presentedViewController ?? self).present(alert, animated: true) }
}

/// WebKit holds a message handler for good: this one lets the viewer go.
private final class Weak: NSObject, WKScriptMessageHandler {
    weak var to: Viewer?
    init(_ to: Viewer) { self.to = to }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { to?.userContentController(controller, didReceive: message) }
}

/// The app's own test (tests/ios.sh): what the page says of itself, written where it asks; and what it is told to press.
enum Test {
    static var watching = false, notes = ""
    static func note(_ words: String) {
        guard let testing else { return }
        notes += "\(String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))) \(words)\n"; try? notes.write(toFile: testing + "/notes.txt", atomically: true, encoding: .utf8)
    }
    static func shop(_ said: [String: Any]) {
        guard let testing else { return }
        note("shop: \(said.mapValues { String(String(describing: $0).prefix(24)) })"); if let record = said["transaction"] as? String { try? record.write(toFile: testing + "/record.txt", atomically: true, encoding: .utf8) }
    }
    /// The pictures Files would show, asked for as Files asks for them.
    static func pictures(of files: [URL], to folder: String) {
        for file in files {
            let ask = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: 160, height: 160), scale: 3, representationTypes: .thumbnail), began = Date()
            QLThumbnailGenerator.shared.generateBestRepresentation(for: ask) { got, problem in
                try? got?.uiImage.pngData()?.write(to: URL(fileURLWithPath: folder + "/picture-\(file.lastPathComponent).png"))
                DispatchQueue.main.async { note("picture of \(file.lastPathComponent): \(got == nil ? "none, \(problem?.localizedDescription ?? "")" : "made") in \(String(format: "%.1f", Date().timeIntervalSince(began))) s") }
            }
        }
    }
    static func watch(_ view: WKWebView, to folder: String) {
        if watching { return }; watching = true; let began = Date(); var pressed = false
        func look() {
            view.evaluateJavaScript("JSON.stringify({ state: document.querySelector('[data-app-state]')?.getAttribute('data-app-state') ?? null, result: window.result ?? null, title: document.title, problems: window.problems ?? null, worker: 'serviceWorker' in navigator, wide: document.documentElement.scrollWidth, words: document.body.innerText.slice(0, 6000), error: document.querySelector('#glb-file-error')?.innerText ?? null })") { answer, problem in
                let text = answer as? String ?? "{\"problem\": \"\(problem?.localizedDescription ?? "none")\"}", over = Date().timeIntervalSince(began)
                try? text.write(toFile: folder + "/page.json", atomically: true, encoding: .utf8)
                let ready = settings["ALMIGHTY3D_PICK"] != nil && text.contains("\"state\":\"empty\"") || text.contains("\"state\":\"ready\"") || text.contains("\"state\":\"error\"") || !text.contains("\"result\":null")
                if ready, !pressed { pressed = true; try? "\(over)".write(toFile: folder + "/ready.txt", atomically: true, encoding: .utf8)
                    let press = settings["ALMIGHTY3D_PRESS"].map { "[...document.querySelectorAll('button')].find((b) => b.innerText.includes(\(String(reflecting: $0))))?.click()" }
                    if let act = settings["ALMIGHTY3D_DO"] ?? press { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { view.evaluateJavaScript(act + "; undefined") } } }
                if over < 150 { DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: look) }
            }
        }
        look()
    }
}
