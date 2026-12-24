import SwiftUI
import WebKit

@main struct R990App: App {
    var body: some Scene { WindowGroup { WebScreen().ignoresSafeArea() } }
}
struct WebScreen: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebController { WebController() }
    func updateUIViewController(_ c: WebController, context: Context) {}
}

/// Affiche index.html et relie son JavaScript au Bluetooth et au micro natifs.
final class WebController: UIViewController, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
    private var web: WKWebView!
    private let speaker = Speaker(), room = RoomAudio(), tick = UISelectionFeedbackGenerator()

    override func viewDidLoad() {
        super.viewDidLoad()
        let config = WKWebViewConfiguration()
        let saved = UserDefaults.standard.string(forKey: "store") ?? ""
        let literal = String(data: try! JSONEncoder().encode(saved), encoding: .utf8)!
        config.userContentController.addUserScript(WKUserScript(source: "window.__saved=\(literal);\n" + bridgeJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "r990")
        web = WKWebView(frame: view.bounds, configuration: config)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        web.isOpaque = false
        let bg = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.106, green: 0.125, blue: 0.137, alpha: 1) : UIColor(red: 0.875, green: 0.89, blue: 0.894, alpha: 1) }
        web.backgroundColor = bg; view.backgroundColor = bg
        view.addSubview(web)
        speaker.onData = { [weak self] d in self?.emit("data", d.base64EncodedString()) }
        speaker.onDrop = { [weak self] in self?.emit("drop", "") }
        let page = Bundle.main.url(forResource: "index", withExtension: "html")!
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }
    private func emit(_ kind: String, _ value: String) { web.evaluateJavaScript("window.__r990.emit('\(kind)','\(value)')") }

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage, replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard let a = m.body as? [String: Any], let op = a["op"] as? String else { return reply(nil, "OperationError|message invalide") }
        let done: (Result<Any, Failure>) -> Void = { r in
            DispatchQueue.main.async { switch r { case .success(let v): reply(v, nil); case .failure(let e): reply(nil, e.name + "|" + e.text) } }
        }
        switch op {
        case "known": done(.success(speaker.known ?? NSNull()))
        case "scan": speaker.scan(done)
        case "connect": speaker.connect(done)
        case "write": speaker.write(Data(base64Encoded: a["data"] as? String ?? "") ?? Data(), done)
        case "disconnect": speaker.disconnect(); done(.success(true))
        case "tick": tick.selectionChanged(); done(.success(true))
        case "save": UserDefaults.standard.set(a["data"] as? String, forKey: "store"); done(.success(true))
        case "copy": UIPasteboard.general.string = a["text"] as? String; done(.success(true))
        case "share": share(a["name"] as? String ?? "reglages.json", a["text"] as? String ?? ""); done(.success(true))
        case "audioStart": room.start(done)
        case "audioNoise": room.noise(); done(.success(true))
        case "audioListen": room.listen(a["sec"] as? Double ?? 1, done)
        case "audioStop": room.stop(); done(.success(true))
        default: done(.failure(Failure("NotSupportedError", op)))
        }
    }
    private func share(_ name: String, _ text: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((name as NSString).lastPathComponent)
        guard (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil else { return }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        present(sheet, animated: true)
    }
    // Les liens s'ouvrent dans Safari, la page de l'appli reste en place.
    func webView(_ w: WKWebView, decidePolicyFor n: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = n.request.url, !u.isFileURL, u.scheme != "about" else { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        if n.navigationType == .linkActivated, u.scheme == "https" { UIApplication.shared.open(u) }
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { speaker.disconnect(); room.stop(); w.reload() }

    #if targetEnvironment(simulator)
    // Essai automatique sur GitHub : le résultat est lu par la compilation.
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        guard ProcessInfo.processInfo.environment["R990_TEST"] != nil else { return }
        let js = """
        const wait=ms=>new Promise(r=>setTimeout(r,ms)), q=s=>document.querySelector(s), out={};
        await wait(1500); out.start=q('#status').textContent; q('#connect').click(); await wait(3500); out.connect=q('#status').textContent;
        try { out.audio=JSON.stringify(await window.__r990.call('audioStart')); const l=await window.__r990.call('audioListen',{sec:1}); out.levels=l.levels.length; } catch(e) { out.audio=String(e.name+' '+e.message); }
        await window.__r990.call('audioStop');
        q('#demo').click(); await wait(1500); out.demo=q('#status').textContent; q('#vup').click(); await wait(400); out.vol=q('#dial .n').textContent;
        q('[data-go=b]').click(); [...document.querySelectorAll('#fixes button')][0].click(); await wait(500); out.eq=q('#eq').getBoundingClientRect().height>50; q('[data-go=a]').click(); out.build=q('#build').textContent;
        const probe=document.createElement('div'); probe.style.cssText='position:fixed;height:env(safe-area-inset-top);width:env(safe-area-inset-bottom)'; document.body.append(probe); const sa=probe.getBoundingClientRect(), nav=q('#tabs').getBoundingClientRect();
        scrollTo(0,0); out.encoche=sa.height; out.titre=Math.round(q('header h1').getBoundingClientRect().top); out.onglets=[Math.round(nav.top),Math.round(nav.bottom),innerHeight]; out.largeur=[document.documentElement.scrollWidth,innerWidth];
        out.miseEnPage=sa.height>20&&out.titre>=sa.height&&Math.abs(nav.bottom-innerHeight)<2&&q('#tabs button').getBoundingClientRect().bottom<=innerHeight-sa.width+1&&out.largeur[0]<=innerWidth;
        out.saved=localStorage.getItem('r990')!==null; return JSON.stringify(out);
        """
        w.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { r in
            let s: String; switch r { case .success(let v): s = "\(v)"; case .failure(let e): s = "ECHEC \(e)" }
            let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? (s + "\nnatif=" + (UserDefaults.standard.string(forKey: "store") == nil ? "vide" : "ok")).write(to: d.appendingPathComponent("test.txt"), atomically: true, encoding: .utf8)
        }
    }
    #endif
}

struct Failure: Error { let name, text: String; init(_ n: String, _ t: String) { name = n; text = t } }
