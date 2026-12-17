import SwiftUI

/// Pick up where you left off: on the way to the resume state the engine passes the logos, the
/// title and the save it continues (quickboot "resume", about 9 s). This covers them with the
/// home screen's art and where the player left off, until the state has loaded.
///
/// It is in when the game's play time (the status panel's data) reaches the state's: the save
/// quickboot continues on the way was made before it, so its time is less. The engine's
/// save-state status going busy and back to 0 also counts (it is busy only for a few ms, so it
/// is easily missed). Without either (the state failed to load, or quickboot gave up) the cover
/// goes after 45 s; "Show the game" takes it away sooner.
struct ResumeCover: View {
    let info: ResumeState.Info
    let art: UIImage?
    let done: () -> Void

    @State private var showButton = false

    var body: some View {
        ZStack {
            Color.black
            if let art {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFill()
                    .opacity(0.45)
                    .blur(radius: 6)
            }
            VStack(spacing: 14) {
                ProgressView().tint(.white).controlSize(.large)
                Text("Picking up where you left off")
                    .font(.title3.weight(.semibold))
                Text("\(info.location.isEmpty ? "Your game" : info.location) · \(info.playTime) played")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                if showButton {
                    Button("Show the game", action: done)
                        .buttonStyle(.bordered)
                        .tint(.white)
                        .padding(.top, 6)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(24)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())   // no taps reach the pad while the title menu is being driven
        .task { await watch() }
    }

    private func watch() async {
        let start = Date()
        var sawBusy = false
        var loaded = false
        while !Task.isCancelled {
            let waited = Date().timeIntervalSince(start)
            let st = ff7_ios_savestate_status()
            if st == 1 { sawBusy = true }
            if sawBusy && st == 0 { break }
            let now = CompanionSnapshot.read()
            if info.playSeconds > 0 && now.time >= Int(info.playSeconds) { loaded = true; break }
            if waited > 45 { EventLog.write("resume cover: no state load seen, gave up"); break }
            if waited > 15 && !showButton { withAnimation { showButton = true } }
            try? await Task.sleep(for: .milliseconds(150))
        }
        guard !Task.isCancelled else { return }
        if sawBusy || loaded {
            EventLog.write(String(format: "resume cover: state in after %.1f s (\(loaded ? "play time" : "status"))", Date().timeIntervalSince(start)))
            try? await Task.sleep(for: .milliseconds(200))   // its first frame drawn
        }
        done()
    }
}
