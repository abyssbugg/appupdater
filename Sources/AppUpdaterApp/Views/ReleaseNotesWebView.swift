import SwiftUI
import WebKit
import AppKit

/// Sandboxed release-notes renderer (T17): JavaScript is disabled, external
/// links open in the default browser, and the HTML is wrapped in a minimal
/// readable stylesheet. Used only when a feed supplies HTML notes.
struct ReleaseNotesWebView: NSViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.underPageBackgroundColor = .clear
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        view.loadHTMLString(Self.wrapped(html), baseURL: nil)
    }

    static func wrapped(_ body: String) -> String {
        """
        <!doctype html>
        <html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        body { font: -apple-system-body; color: #1d1d1f; background: transparent; margin: 0; padding: 0; }
        a { color: #0a66c2; }
        code, pre { font-family: ui-monospace, monospace; }
        img { max-width: 100%; height: auto; }
        </style></head><body>\(body)</body></html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        @MainActor
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               url.scheme?.lowercased() == "https" {
                NSWorkspace.shared.open(url)
                return .cancel
            }
            return .allow
        }
    }
}
