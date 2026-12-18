import SwiftUI

/// Pick up where you left off: on the way to the resume state the engine passes the logos, the
/// title and the save it continues (quickboot "resume", about 9 s). This covers them with the
/// home screen's art and where the player left off, until the state has loaded.
///
/// It is in when the game's play time (the status panel's data) is the state's, within 2 s: the
/// save quickboot continues on the way (always the first slot) has another time, earlier or,
/// from another playthrough, later. The engine's
/// save-state status going busy and back to 0 also counts (it is busy only for a few ms, so it
/// is easily missed). Without either (the state failed to load, or quickboot gave up) the cover
/// goes after 45 s of the game running (time it is stopped, in the background, does not count);
/// "Show the game" takes it away sooner.
struct ResumeCover: View {
    let info: ResumeState.Info
    let art: UIImage?
    let done: () -> Void

    @State private var showButton = false

    var body: some View {
        ResumeCoverFace(info: info, art: art, showGame: showButton ? done : nil)
            .contentShape(Rectangle())   // no taps reach the pad while the title menu is being driven
            .task { await watch() }
    }

    private func watch() async {
        var waited = 0.0, last = Date()
        var sawBusy = false
        var loaded = false
        while !Task.isCancelled {
            let now = Date()
            if ff7_platform_paused() == 0 { waited += min(now.timeIntervalSince(last), 0.5) }   // the game going
            last = now
            let st = ff7_ios_savestate_status()
            if st == 1 { sawBusy = true }
            if sawBusy && st == 0 { break }
            let t = CompanionSnapshot.read().time
            if info.playSeconds > 0 && abs(t - Int(info.playSeconds)) <= 2 { loaded = true; break }
            if waited > 45 { EventLog.write("resume cover: no state load seen, gave up"); break }
            if waited > 15 && !showButton { withAnimation { showButton = true } }
            try? await Task.sleep(for: .milliseconds(150))
        }
        guard !Task.isCancelled else { return }
        if sawBusy || loaded {
            EventLog.write(String(format: "resume cover: state in after %.1f s (\(loaded ? "play time" : "status"))", waited))
            try? await Task.sleep(for: .milliseconds(200))   // its first frame drawn
        }
        done()
    }
}

/// What the cover shows: here (ResumeCover), and on the TV in TV mode (TVRootView), where it
/// has no button and the device's cover says when it goes.
struct ResumeCoverFace: View {
    let info: ResumeState.Info
    let art: UIImage?
    var onTV = false
    /// "Show the game", once it has been a while.
    var showGame: (() -> Void)?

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
            VStack(spacing: onTV ? 28 : 14) {
                ProgressView().tint(.white).controlSize(onTV ? .extraLarge : .large)
                Text("Picking up where you left off")
                    .font(onTV ? .system(size: 48, weight: .semibold) : .title3.weight(.semibold))
                Text("\(info.location.isEmpty ? "Your game" : info.location) · \(info.playTime) played")
                    .font(onTV ? .system(size: 28) : .subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                if let showGame {
                    Button("Show the game", action: showGame)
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
    }
}
