import SwiftUI
import UIKit
import VLCKitSPM

/// Observable wrapper around a `VLCMediaPlayer`. VLCKit decodes virtually any
/// container/codec (MP4, MOV, MKV, AVI, FLV, WMV, HLS…), so this powers both
/// local file playback and streaming of videos found in the browser.
final class VLCPlayerModel: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    let player = VLCMediaPlayer()

    @Published var isPlaying = false
    @Published var position: Float = 0          // 0...1
    @Published var timeLabel = "00:00"
    @Published var remainingLabel = "-00:00"
    @Published var isBuffering = true
    @Published var hasEnded = false

    private var isScrubbing = false

    override init() {
        super.init()
        player.delegate = self
    }

    func load(url: URL) {
        let media = VLCMedia(url: url)
        player.media = media
        player.play()
    }

    func togglePlay() {
        if player.isPlaying { player.pause() } else { player.play() }
    }

    func play() { player.play() }
    func stop() { player.stop() }

    func seek(to fraction: Float) {
        isScrubbing = true
        player.position = fraction
        position = fraction
        // Allow the delegate to resume driving the slider shortly after.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.isScrubbing = false
        }
    }

    func skip(seconds: Int32) {
        if seconds >= 0 { player.jumpForward(seconds) }
        else { player.jumpBackward(-seconds) }
    }

    // MARK: VLCMediaPlayerDelegate

    func mediaPlayerStateChanged(_ aNotification: Notification!) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isPlaying = self.player.isPlaying
            switch self.player.state {
            case .buffering, .opening:
                self.isBuffering = !self.player.isPlaying
            case .ended, .stopped:
                self.hasEnded = self.player.state == .ended
                self.isBuffering = false
            case .error:
                self.isBuffering = false
            default:
                self.isBuffering = false
            }
        }
    }

    func mediaPlayerTimeChanged(_ aNotification: Notification!) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isScrubbing else { return }
            self.isBuffering = false
            self.position = self.player.position
            self.timeLabel = self.player.time.stringValue ?? "00:00"
            if let remaining = self.player.remainingTime?.stringValue {
                self.remainingLabel = remaining
            }
        }
    }
}

/// Hosts the VLC drawable surface (a plain UIView VLC renders into).
struct VLCVideoSurface: UIViewRepresentable {
    let model: VLCPlayerModel

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        model.player.drawable = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Full-screen video player with a scrubber and transport controls.
struct VideoPlayerView: View {
    let url: URL
    let title: String

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = VLCPlayerModel()
    @State private var controlsVisible = true
    @State private var hideWork: DispatchWorkItem?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VLCVideoSurface(model: model)
                .ignoresSafeArea()
                .onTapGesture { toggleControls() }

            if model.isBuffering {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.4)
            }

            if controlsVisible {
                controls
                    .transition(.opacity)
            }
        }
        .statusBar(hidden: true)
        .onAppear {
            model.load(url: url)
            scheduleAutoHide()
        }
        .onDisappear { model.stop() }
    }

    private var controls: some View {
        VStack {
            HStack {
                Button { model.stop(); dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.title2.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer()
            }
            .foregroundColor(.white)
            .padding()

            Spacer()

            HStack(spacing: 44) {
                Button { model.skip(seconds: -10); scheduleAutoHide() } label: {
                    Image(systemName: "gobackward.10").font(.title)
                }
                Button { model.togglePlay(); scheduleAutoHide() } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 52))
                }
                Button { model.skip(seconds: 10); scheduleAutoHide() } label: {
                    Image(systemName: "goforward.10").font(.title)
                }
            }
            .foregroundColor(.white)

            Spacer()

            HStack(spacing: 10) {
                Text(model.timeLabel)
                    .font(.caption.monospacedDigit())
                Slider(value: Binding(
                    get: { model.position },
                    set: { model.seek(to: $0) }
                ), in: 0...1)
                Text(model.remainingLabel)
                    .font(.caption.monospacedDigit())
            }
            .foregroundColor(.white)
            .padding()
        }
        .background(
            LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.55)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        )
    }

    private func toggleControls() {
        withAnimation { controlsVisible.toggle() }
        if controlsVisible { scheduleAutoHide() }
    }

    private func scheduleAutoHide() {
        hideWork?.cancel()
        let work = DispatchWorkItem {
            withAnimation { controlsVisible = false }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }
}
