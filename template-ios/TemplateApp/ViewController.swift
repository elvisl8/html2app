import UIKit
import WebKit

/// Minimal WKWebView shell. Reads its behaviour from the bundled config.json,
/// mirroring the Android template (template/.../MainActivity.java) wherever
/// the platform allows it. Only iOS 15 APIs are used.
final class ViewController: UIViewController, WKNavigationDelegate {

    // MARK: - Config

    private struct Config {
        var url = ""
        var mode = "url"
        var entry = "index.html"
        var title = ""
        var color = UIColor(red: 0x21 / 255.0, green: 0x96 / 255.0, blue: 0xF3 / 255.0, alpha: 1)
        var fullscreen = false
        var orientation = "auto"
        var darkMode = "off"
        var externalLinks = false
        var progressBar = false
        var offlinePage = true
        var reloadButton = false
        var hideSystemBars = false
        var keepScreenOn = false
        var pinchZoom = false
        var loadingColor = false
        var desktopMode = false
        var userAgent = ""
    }

    private var config = Config()
    private var webView: WKWebView!
    private var progressView: UIProgressView?
    private var errorView: UIView?
    private var failedURL: URL?
    private var startHost: String?
    private var loadedHost: String?

    // MARK: - View lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        config = Self.readConfig()

        if config.darkMode == "always" {
            overrideUserInterfaceStyle = .dark
        }
        if config.keepScreenOn {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        if config.hideSystemBars {
            setNeedsStatusBarAppearanceUpdate()
        }

        buildWebView()
        buildNavigationBar()
        buildProgressBar()
        buildErrorView()
        loadStartPage()
    }

    deinit {
        if progressView != nil {
            webView?.removeObserver(self, forKeyPath: "estimatedProgress")
        }
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        switch config.orientation {
        case "portrait": return .portrait
        case "landscape": return .landscape
        default: return .all
        }
    }

    override var prefersStatusBarHidden: Bool {
        config.hideSystemBars
    }

    // MARK: - Config loading

    private static func readConfig() -> Config {
        var result = Config()
        guard
            let url = Bundle.main.url(forResource: "config", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return result }
        if let value = json["url"] as? String { result.url = value }
        if let value = json["mode"] as? String { result.mode = value }
        if let value = json["entry"] as? String { result.entry = value }
        if let value = json["title"] as? String { result.title = value }
        if let value = json["color"] as? String, let parsed = color(fromHex: value) {
            result.color = parsed
        }
        if let value = json["fullscreen"] as? Bool { result.fullscreen = value }
        if let value = json["orientation"] as? String { result.orientation = value }
        if let value = json["darkMode"] as? String { result.darkMode = value }
        if let value = json["externalLinks"] as? Bool { result.externalLinks = value }
        if let value = json["progressBar"] as? Bool { result.progressBar = value }
        if let value = json["offlinePage"] as? Bool { result.offlinePage = value }
        if let value = json["reloadButton"] as? Bool { result.reloadButton = value }
        if let value = json["hideSystemBars"] as? Bool { result.hideSystemBars = value }
        if let value = json["keepScreenOn"] as? Bool { result.keepScreenOn = value }
        if let value = json["pinchZoom"] as? Bool { result.pinchZoom = value }
        if let value = json["loadingColor"] as? Bool { result.loadingColor = value }
        if let value = json["desktopMode"] as? Bool { result.desktopMode = value }
        if let value = json["userAgent"] as? String { result.userAgent = value }
        return result
    }

    /// Parses a #RRGGBB color string. Returns nil for anything else, so the
    /// caller keeps the default color.
    private static func color(fromHex hex: String) -> UIColor? {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        let red = CGFloat((value >> 16) & 0xFF) / 255.0
        let green = CGFloat((value >> 8) & 0xFF) / 255.0
        let blue = CGFloat(value & 0xFF) / 255.0
        return UIColor(red: red, green: green, blue: blue, alpha: 1)
    }

    /// White text on dark colors, black text on light ones, like the Android
    /// template's luminance check.
    private static func contrastingTextColor(for color: UIColor) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return .white }
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        return luminance < 0.5 ? .white : .black
    }

    /// Whether [host] belongs to [site], ignoring a leading www. and
    /// allowing either side to be a subdomain of the other.
    private static func sameSite(_ host: String, _ site: String?) -> Bool {
        guard let site else { return false }
        let a = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let b = site.hasPrefix("www.") ? String(site.dropFirst(4)) : site
        return a == b || a.hasSuffix("." + b) || b.hasSuffix("." + a)
    }

    // MARK: - Building the UI

    private func buildWebView() {
        let pageConfig = WKWebViewConfiguration()
        if config.pinchZoom {
            // Pages that disable zoom via <meta name="viewport"> get the
            // restriction rewritten so a pinch can still zoom.
            let source = """
                var metas = document.getElementsByTagName('meta');
                for (var i = 0; i < metas.length; i++) {
                  if (metas[i].name === 'viewport') {
                    metas[i].content = 'width=device-width, initial-scale=1.0, maximum-scale=10.0, user-scalable=yes';
                  }
                }
                """
            let script = WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            pageConfig.userContentController.addUserScript(script)
        }
        if config.desktopMode {
            pageConfig.defaultWebpagePreferences.preferredContentMode = .desktop
        }

        let webView = WKWebView(frame: .zero, configuration: pageConfig)
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        let userAgent = config.userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        if !userAgent.isEmpty {
            webView.customUserAgent = userAgent
        }
        if config.loadingColor {
            webView.isOpaque = false
            webView.backgroundColor = config.color
            view.backgroundColor = config.color
        }
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        self.webView = webView
    }

    private func buildNavigationBar() {
        guard let navigationController else { return }
        if config.fullscreen {
            navigationController.setNavigationBarHidden(true, animated: false)
            return
        }
        navigationItem.title = config.title
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = config.color
        appearance.titleTextAttributes = [.foregroundColor: Self.contrastingTextColor(for: config.color)]
        navigationController.navigationBar.standardAppearance = appearance
        navigationController.navigationBar.scrollEdgeAppearance = appearance
        navigationController.navigationBar.compactAppearance = appearance
        if config.reloadButton {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                barButtonSystemItem: .refresh, target: self, action: #selector(reloadTapped))
        }
    }

    private func buildProgressBar() {
        guard config.progressBar else { return }
        let bar = UIProgressView(progressViewStyle: .bar)
        bar.progressTintColor = config.color
        bar.trackTintColor = .clear
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.isHidden = true
        view.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        progressView = bar
        webView.addObserver(self, forKeyPath: "estimatedProgress", options: .new, context: nil)
    }

    private func buildErrorView() {
        guard config.offlinePage else { return }
        let overlay = UIView()
        overlay.backgroundColor = .systemBackground
        overlay.isHidden = true
        overlay.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = "Can't reach this page"
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.textAlignment = .center

        let hintLabel = UILabel()
        hintLabel.text = "Check your connection and try again."
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0

        var buttonConfig = UIButton.Configuration.filled()
        buttonConfig.title = "Retry"
        buttonConfig.baseBackgroundColor = config.color
        buttonConfig.baseForegroundColor = Self.contrastingTextColor(for: config.color)
        buttonConfig.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 24, bottom: 8, trailing: 24)
        buttonConfig.cornerStyle = .medium
        let retryButton = UIButton(configuration: buttonConfig)
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(hintLabel)
        stack.addArrangedSubview(retryButton)
        overlay.addSubview(stack)
        view.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: overlay.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: overlay.trailingAnchor, constant: -32),
        ])
        errorView = overlay
    }

    // MARK: - Loading

    private func loadStartPage() {
        if config.mode == "local" {
            guard
                let siteURL = Bundle.main.url(forResource: "site", withExtension: nil),
                let entryURL = URL(string: config.entry, relativeTo: siteURL)
            else { return }
            startHost = nil
            webView.loadFileURL(entryURL, allowingReadAccessTo: siteURL)
            return
        }
        guard let url = URL(string: config.url) else { return }
        startHost = url.host
        webView.load(URLRequest(url: url))
    }

    @objc private func reloadTapped() {
        if let failedURL {
            webView.load(URLRequest(url: failedURL))
        } else {
            webView.reload()
        }
    }

    @objc private func retryTapped() {
        reloadTapped()
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        if keyPath == "estimatedProgress" {
            let progress = Float(webView.estimatedProgress)
            progressView?.progress = progress
            progressView?.isHidden = progress >= 1.0
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme != "http" && scheme != "https" {
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
            return
        }
        if config.externalLinks, navigationAction.navigationType == .linkActivated {
            if startHost == nil {
                // Local site: any web link leaves the app.
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            // Until the first page is up, redirects of the start URL stay in
            // the app, and that page's host counts as the app's own.
            if let host = url.host, let loadedHost,
               !Self.sameSite(host, startHost), !Self.sameSite(host, loadedHost) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failedURL = nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if loadedHost == nil {
            loadedHost = webView.url?.host
        }
        if config.loadingColor {
            // Pages without a background of their own must not turn the
            // app color.
            webView.isOpaque = true
            webView.backgroundColor = config.darkMode == "always" ? .black : .white
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if failedURL == nil {
            errorView?.isHidden = true
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showError(for: webView.url, error: error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showError(for: webView.url, error: error)
    }

    private func showError(for url: URL?, error: Error) {
        guard config.offlinePage else { return }
        if (error as NSError).code == NSURLErrorCancelled { return }
        failedURL = url
        errorView?.isHidden = false
    }
}
