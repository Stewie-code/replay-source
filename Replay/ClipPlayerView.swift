import AVKit
import SwiftUI

struct ClipPlayerView: View {
    let clip: ReplayClip

    @Environment(\.dismiss) private var dismiss
    @State private var player = AVPlayer()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("回放片段")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("\(clipDuration(clip.duration)) · \(clip.createdAt.formatted(.dateTime.hour().minute().second()))")
                        .font(.footnote)
                        .foregroundStyle(ReplayColors.secondary)
                }
                Spacer()
                ShareLink(item: clip.url) {
                    Label("分享 MP4", systemImage: "square.and.arrow.up")
                        .labelStyle(.iconOnly)
                        .frame(width: 36, height: 36)
                }
                Button {
                    dismiss()
                } label: {
                    Label("关闭回放", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(width: 36, height: 36)
                }
            }
            .buttonStyle(.plain)

            Group {
                #if os(macOS)
                MacVideoPlayer(player: player)
                #else
                VideoPlayer(player: player)
                #endif
            }
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .accessibilityIdentifier("clip.player")
        }
        .padding(18)
        .background(ReplayColors.background)
        .foregroundStyle(ReplayColors.text)
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(minWidth: 640, idealWidth: 850, minHeight: 490, idealHeight: 610)
        #endif
        .task(id: clip.id) {
            player.replaceCurrentItem(with: AVPlayerItem(url: clip.url))
            player.play()
        }
        .onDisappear {
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
    }
}

#if os(macOS)
private struct MacVideoPlayer: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player {
            view.player = player
        }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player = nil
    }
}
#endif
