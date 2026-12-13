import SwiftUI
import UIKit

/// FF7Recomp's repo for app stores, three ways: SideStore and AltStore add it from a link; for
/// FlareStore and other stores the link is copied, to paste as a source or repo. A store that
/// isn't on the device: the link is copied instead, and the alert says so.
struct RepoButtons: View {
    @Environment(\.openURL) private var openURL
    @State private var notice: String?
    @State private var copied = false

    var body: some View {
        Button { add("sidestore", "SideStore") } label: {
            Label("Add to SideStore", systemImage: "plus.app")
        }
        Button { add("altstore", "AltStore") } label: {
            Label("Add to AltStore", systemImage: "plus.app")
        }
        Button {
            copy()
            notice = "Add it in FlareStore, or another app store, as a source or repo."
        } label: {
            Label(copied ? "Repo Link Copied" : "Copy Repo Link for FlareStore", systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .alert("Repo link copied", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(notice ?? "")\n\n\(BuilderUpdate.sourceURL.absoluteString)")
        }
    }

    private func add(_ scheme: String, _ store: String) {
        openURL(BuilderUpdate.addSourceLink(scheme)) { accepted in
            if !accepted {
                copy()
                notice = "\(store) isn't on this \(Device.name), so the link is copied instead. Add it in your app store as a source or repo."
            }
        }
    }

    private func copy() {
        UIPasteboard.general.url = BuilderUpdate.sourceURL
        copied = true
    }
}
