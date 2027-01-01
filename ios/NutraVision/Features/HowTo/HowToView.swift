import SwiftUI

/// The how-to video with its chapters, and the same steps as text for anyone who can't watch or hear it.
struct HowToView: View {
    @State private var model = HowToPlayer()

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    video
                        .frame(maxWidth: 280)  // 9:16, so about 500 high: the steps still show below
                        .frame(maxWidth: .infinity)
                        .id("video")
                    if model.failed {
                        Text("The video can't be played. You can read every step below.")
                            .font(.subheadline).foregroundStyle(Theme.bad)
                    }
                    Text("Steps").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("Tap a title to play that part, or read the steps.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ForEach(HowToChapter.all) { chapter in
                        ChapterCard(chapter: chapter, isPlaying: model.chapter?.id == chapter.id) {
                            model.play(from: chapter)
                            withAnimation { scroll.scrollTo("video", anchor: .top) }
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("How to use the app")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { model.leave() }
    }

    @ViewBuilder private var video: some View {
        if model.player != nil {
            HowToPlayerView(model: model)
                .aspectRatio(9 / 16, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        } else {
            Button { model.play() } label: {
                Image(uiImage: UIImage(named: "how-to-poster.jpg") ?? UIImage()).resizable().aspectRatio(9 / 16, contentMode: .fit)
                    .overlay {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 88))
                            .foregroundStyle(.white, Theme.accent2)
                            .shadow(radius: 8)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play the video")
            .accessibilityHint("1 minute 40 seconds, with captions")
        }
    }
}

private struct ChapterCard: View {
    let chapter: HowToChapter
    let isPlaying: Bool
    let play: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: play) {
                HStack {
                    Image(systemName: isPlaying ? "speaker.wave.2.fill" : "play.circle.fill")
                        .font(.title3).foregroundStyle(Theme.accent2).accessibilityHidden(true)
                    Text(chapter.title).font(.headline).multilineTextAlignment(.leading)
                    Spacer()
                    Text(chapter.time).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(chapter.title)
            .accessibilityHint("Plays this part of the video")
            .accessibilityAddTraits(isPlaying ? .isSelected : [])
            ForEach(chapter.steps, id: \.self) { step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").accessibilityHidden(true)
                    Text(step)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
