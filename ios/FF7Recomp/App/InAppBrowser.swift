import SafariServices
import SwiftUI

/// A web page in a card over the app (Safari's in-app browser), for pages the player should
/// see without FF7Recomp going to the background: in the background iOS stops the app's network,
/// so a sign-in waiting on GitHub would never hear back. Present it with `.sheet(item:)`.
struct InAppBrowser: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.barCollapsingEnabled = true
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.dismissButtonStyle = .close
        vc.preferredControlTintColor = .tintColor
        return vc
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
