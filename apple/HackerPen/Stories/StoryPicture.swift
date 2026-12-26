import HackerPenKit
import SwiftUI

/// The picture of a story, or the icon of its website where there is none.
///
/// The place has its size from the start, so nothing moves when the picture arrives.
struct StoryPicture: View {
    let story: Story
    let size: CGSize
    /// Whether the picture is at the edge of a block, which has round corners itself, and grows with it.
    var fillsBlock = false

    @State private var loaded: StoryImage?
    @State private var height: CGFloat = 0
    @Environment(Previews.self) private var previews
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Color.surface
            .overlay {
                if !story.isPlaceholder, let image = previews.knownImage(of: story, filling: pixels) ?? loaded {
                    content(for: image)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width)
            .frame(minHeight: size.height, idealHeight: size.height, maxHeight: fillsBlock ? .infinity : size.height)
            .clipShape(.rect(cornerRadius: fillsBlock ? 0 : size.width < 200 ? 12 : 16))
            .unredacted()
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            .task(id: Request(pixels: pixels, readsLinkedPages: previews.readsLinkedPages)) { await load() }
            // The title says what the story is about.
            .accessibilityHidden(true)
    }

    private struct Request: Hashable {
        let pixels: CGSize
        let readsLinkedPages: Bool
    }

    private var pixels: CGSize {
        CGSize(width: size.width * displayScale, height: max(size.height, height) * displayScale)
    }

    @ViewBuilder private func content(for image: StoryImage) -> some View {
        switch image {
        case .photo(let picture):
            Image(decorative: picture, scale: displayScale)
                .resizable()
                .scaledToFill()
        case .graphic(let picture):
            Image(decorative: picture, scale: displayScale)
                .resizable()
                .scaledToFill()
                // Most of them have a white background, which would be the brightest thing on a dark page.
                .opacity(colorScheme == .dark ? 0.85 : 1)
        case .icon(let icon):
            let side = size.height * StoryImage.iconScale
            Image(decorative: icon, scale: displayScale)
                .resizable()
                .scaledToFit()
                .frame(width: side, height: side)
                .clipShape(.rect(cornerRadius: side * 0.22))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.highlight)
        case .nothing:
            InitialTile(story: story, size: size)
        }
    }

    private func load() async {
        guard !story.isPlaceholder else { return }
        if let known = previews.knownImage(of: story, filling: pixels) {
            // It stays until the next one arrives when the place changes its size.
            loaded = known
            return
        }
        let image = await previews.image(of: story, filling: pixels)
        guard !Task.isCancelled else { return }
        withAnimation(reducesMotion || loaded != nil ? nil : .easeOut(duration: 0.25)) { loaded = image }
    }
}

/// Safari does the same for favorites without an icon.
private struct InitialTile: View {
    let story: Story
    let size: CGSize

    var body: some View {
        Group {
            if let initial = story.siteInitial {
                Text(initial)
                    .font(.system(size: size.height * 0.5, weight: .semibold, design: .serif))
            } else {
                Image(systemName: story.isShowPost ? Feed.show.symbol : Feed.ask.symbol)
                    .font(.system(size: size.height * 0.36))
            }
        }
        .foregroundStyle(.brand)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.highlight)
    }
}

extension Story {
    fileprivate var isShowPost: Bool { title?.hasPrefix("Show HN") == true }
}
