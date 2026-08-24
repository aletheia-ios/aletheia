//
//  DetailsCovers.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Kingfisher
import SwiftUI

struct DetailsCovers: View {
    let covers: [Cover]
    let referer: URL?
    let isSaving: Bool
    var onSetPreferred: (Int64?) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var viewing: Int64?
    @State private var automatic: Bool
    @State private var touched = false
    @State private var previewing: Cover?
    @State private var saved = false
    @State private var saveFailed = false
    @Namespace private var zoom

    init(covers: [Cover], referer: URL?, isSaving: Bool, onSetPreferred: @escaping (Int64?) -> Void)
    {
        self.covers = covers
        self.referer = referer
        self.isSaving = isSaving
        self.onSetPreferred = onSetPreferred
        let preferred = covers.first(where: \.isPreferred)?.id
        _automatic = State(initialValue: preferred == nil)
        _viewing = State(initialValue: preferred ?? covers.first?.id)
    }

    private enum Layout {
        static let thumbHeight: CGFloat = 104
        static let thumbRatio: CGFloat = 1000.0 / 1414.0
        static let thumbScaleFalloff: CGFloat = 0.14
        static let thumbArc: CGFloat = 8
        static let heroParallax: CGFloat = 40
        static let heroScaleFalloff: CGFloat = 0.12
        static let ringWidth: CGFloat = 2.5
        static let selectedLift: CGFloat = 1.06
        static let controlHeight: CGFloat = 56
        static let backdropBlur: CGFloat = 70
        static let backdropScale: CGFloat = 1.4
        static let backdropDim: Double = 0.62
        static let backdropSaturation: Double = 1.3
        static let fillOpacity: Double = 0.1
        static let heroShadow: CGFloat = 24
        static let heroInset: CGFloat = 0.82
        static let savingOpacity: Double = 0.6
        static let sourceIcon: CGFloat = 18
        static let thumbIcon: CGFloat = 14
        static let iconPadding: CGFloat = 4
        static let settle: Animation = .smooth(duration: 0.25)
    }

    private var preferredId: Int64? {
        covers.first(where: \.isPreferred)?.id
    }

    private var staged: Int64? {
        automatic ? nil : viewing
    }

    private var changed: Bool {
        staged != preferredId
    }

    private var current: Cover? {
        viewing.flatMap { id in covers.first { $0.id == id } } ?? covers.first
    }

    private var sourceCount: Int {
        Set(covers.compactMap(\.sourceName)).count
    }

    var body: some View {
        NavigationStack {
            Content
                .background { Backdrop }
                .navigationTitle("Covers")
                .navigationSubtitle(
                    "^[\(covers.count) cover](inflect: true) · ^[\(sourceCount) source](inflect: true)"
                )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { dismiss() }
                            .disabled(isSaving)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Save") {
                            if changed { onSetPreferred(staged) }
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .disabled(isSaving)
                    }
                }
        }
        .presentationDetents([.large])
        .sensoryFeedback(.selection, trigger: staged)
        .sensoryFeedback(.success, trigger: saved)
        .sensoryFeedback(.error, trigger: saveFailed)
        .fullScreenCover(item: $previewing) { cover in
            CoverPreview(cover: cover, referer: referer, covers: covers, zoom: zoom)
        }
        .onChange(of: covers) { _, latest in
            guard !touched else { return }
            let preferred = latest.first(where: \.isPreferred)?.id
            automatic = preferred == nil
            viewing = preferred ?? latest.first?.id
        }
    }

    @ViewBuilder
    private var Content: some View {
        if covers.isEmpty {
            EmptyState
        } else {
            VStack(spacing: 0) {
                Hero
                Caption
                Filmstrip
                Explanation
                Bar
            }
            .opacity(isSaving ? Layout.savingOpacity : 1)
        }
    }

    private func pick(_ id: Int64) {
        touched = true
        viewing = id
        automatic = false
    }
}

// MARK: - Hero

extension DetailsCovers {
    fileprivate var Hero: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(covers) { cover in
                    Artwork(cover)
                        .containerRelativeFrame(.horizontal)
                        .id(cover.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: heroPosition, anchor: .center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var heroPosition: Binding<Int64?> {
        Binding(
            get: { viewing },
            set: { latest in
                guard let latest, latest != viewing else { return }
                pick(latest)
            }
        )
    }

    fileprivate func Artwork(_ cover: Cover) -> some View {
        KFImage(cover.artwork)
            .requestModifier(AnyModifier.referer(referer))
            .resizable()
            .placeholder { Placeholder.shimmer() }
            .fade(duration: 0.25)
            .scaledToFit()
            .clipShape(.rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
            .shadow(
                color: .black.opacity(0.5),
                radius: Layout.heroShadow,
                y: dimensions.spacing.space8
            )
            .contentShape(.rect)
            .tappable { previewing = cover }
            .matchedTransitionSource(id: cover.id, in: zoom)
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content
                    .offset(x: phase.value * -Layout.heroParallax)
                    .scaleEffect(1 - abs(phase.value) * Layout.heroScaleFalloff)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .accessibilityLabel(cover.sourceName.map { "Cover from \($0)" } ?? "Cover")
            .accessibilityHint("Opens fullscreen")
    }

    fileprivate var Caption: some View {
        HStack(spacing: dimensions.spacing.space8) {
            if !automatic, let icon = current?.sourceIcon {
                Image(icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.sourceIcon, height: Layout.sourceIcon)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
            }

            Text(captionText)
                .font(.footnote)
                .fontWeight(.medium)
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .padding(.top, dimensions.spacing.space12)
        .padding(.bottom, dimensions.spacing.space8)
        .animation(Layout.settle, value: current?.id)
        .animation(Layout.settle, value: automatic)
    }

    private var captionText: String {
        if automatic { return "Automatic · decided by source priority" }
        return current?.sourceName ?? "Source removed"
    }
}

// MARK: - Filmstrip

extension DetailsCovers {
    fileprivate var Filmstrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: dimensions.spacing.space8) {
                    ForEach(covers) { cover in
                        Thumb(cover)
                            .tappable { pick(cover.id) }
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space12)
            }
            .onAppear {
                guard let viewing else { return }
                proxy.scrollTo(viewing, anchor: .center)
            }
            .onChange(of: viewing) { _, latest in
                guard let latest else { return }
                withAnimation(Layout.settle) { proxy.scrollTo(latest, anchor: .center) }
            }
        }
        .frame(height: Layout.thumbHeight * Layout.selectedLift + dimensions.spacing.space24)
    }

    fileprivate func Thumb(_ cover: Cover) -> some View {
        let selected = staged == cover.id

        return KFImage(cover.artwork)
            .requestModifier(AnyModifier.referer(referer))
            .resizable()
            .placeholder { Placeholder.shimmer() }
            .fade(duration: 0.25)
            .scaledToFill()
            .frame(
                width: Layout.thumbHeight * Layout.thumbRatio,
                height: Layout.thumbHeight
            )
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                if let icon = cover.sourceIcon {
                    Image(icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.thumbIcon, height: Layout.thumbIcon)
                        .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
                        .padding(Layout.iconPadding)
                }
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: dimensions.radius.radius8, style: .continuous)
                        .strokeBorder(Palette.brand, lineWidth: Layout.ringWidth)
                }
            }
            .scaleEffect(selected ? Layout.selectedLift : 1)
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content
                    .scaleEffect(1 - abs(phase.value) * Layout.thumbScaleFalloff)
                    .offset(y: abs(phase.value) * Layout.thumbArc)
            }
            .id(cover.id)
            .contentShape(.rect)
            .accessibilityLabel(cover.sourceName.map { "Cover from \($0)" } ?? "Cover")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .animation(Layout.settle, value: selected)
    }
}

// MARK: - Bar

extension DetailsCovers {
    fileprivate var Explanation: some View {
        Text("The one you pick is shown everywhere: your library, search results, and this screen.")
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.6))
            .multilineTextAlignment(.center)
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space12)
    }

    @ViewBuilder
    fileprivate var Bar: some View {
        if let current {
            GlassEffectContainer(spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space8) {
                    AutomaticToggle
                    Overflow(current)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space16)
            .animation(Layout.settle, value: automatic)
        }
    }

    fileprivate var AutomaticToggle: some View {
        Button {
            touched = true
            automatic.toggle()
        } label: {
            Label(
                automatic ? "Using Automatic" : "Use Automatic",
                systemImage: "wand.and.stars"
            )
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(automatic ? Palette.brandText : .textPrimary)
            .lineLimit(1)
            .contentTransition(.opacity)
            .padding(.horizontal, dimensions.spacing.space16)
            .frame(maxWidth: .infinity)
            .frame(height: Layout.controlHeight)
        }
        .buttonStyle(.plain)
        .glassEffect(
            automatic
                ? .regular.tint(Palette.brand.opacity(0.3)).interactive()
                : .regular.interactive(),
            in: .capsule
        )
        .disabled(isSaving)
        .accessibilityLabel(automatic ? "Using automatic cover" : "Use automatic cover")
        .accessibilityHint("Lets source priority decide the cover")
        .accessibilityAddTraits(automatic ? .isSelected : [])
    }

    fileprivate func Overflow(_ cover: Cover) -> some View {
        Menu {
            ShareLink(item: cover.url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }

            Button {
                save(cover)
            } label: {
                Label("Save to Photos", systemImage: "square.and.arrow.down")
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(.textPrimary)
                .frame(width: Layout.controlHeight, height: Layout.controlHeight)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("More actions")
    }
}

// MARK: - Chrome

extension DetailsCovers {
    @ViewBuilder
    fileprivate var Backdrop: some View {
        Color.black
            .overlay {
                if let current {
                    KFImage(current.artwork)
                        .requestModifier(AnyModifier.referer(referer))
                        .resizable()
                        .placeholder { Color.clear }
                        .fade(duration: 0.25)
                        .scaledToFill()
                        .scaleEffect(Layout.backdropScale)
                        .blur(radius: Layout.backdropBlur)
                        .saturation(Layout.backdropSaturation)
                        .overlay(Scrim)
                        .transition(.opacity)
                        .id(current.id)
                }
            }
            .ignoresSafeArea()
            .animation(.smooth(duration: 0.35), value: current?.id)
    }

    fileprivate var Scrim: some View {
        LinearGradient(
            colors: [
                .black.opacity(Layout.backdropDim * 0.7),
                .black.opacity(Layout.backdropDim),
                .black.opacity(min(Layout.backdropDim * 1.4, 1)),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    fileprivate var Placeholder: some View {
        Rectangle().fill(.primary.opacity(Layout.fillOpacity))
    }

    fileprivate var EmptyState: some View {
        ContentUnavailableView(
            "No Covers",
            systemImage: "photo.on.rectangle",
            description: Text("This series has no covers stored yet")
        )
    }

    fileprivate func save(_ cover: Cover) {
        let options: KingfisherOptionsInfo = [.requestModifier(AnyModifier.referer(referer))]

        KingfisherManager.shared.retrieveImage(with: cover.artwork, options: options) { result in
            guard case .success(let value) = result else {
                saveFailed.toggle()
                return
            }
            UIImageWriteToSavedPhotosAlbum(value.image, nil, nil, nil)
            saved.toggle()
        }
    }
}

// MARK: - Fullscreen

private struct CoverPreview: View {
    let cover: DetailsCovers.Cover
    let referer: URL?
    let covers: [DetailsCovers.Cover]
    let zoom: Namespace.ID

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var showing: Int64?
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero

    private enum Layout {
        static let doubleTapScale: CGFloat = 2.5
        static let minScale: CGFloat = 1
        static let maxScale: CGFloat = 6
        static let settle: Animation = .spring(response: 0.3, dampingFraction: 0.8)
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            TabView(selection: $showing) {
                ForEach(covers) { entry in
                    Zoomable(entry)
                        .tag(Optional(entry.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: covers.count > 1 ? .automatic : .never))
        }
        .overlay(alignment: .topTrailing) { Close }
        .navigationTransition(.zoom(sourceID: cover.id, in: zoom))
        .onAppear { showing = cover.id }
        .onChange(of: showing) { _, _ in reset() }
    }

    private func Zoomable(_ entry: DetailsCovers.Cover) -> some View {
        KFImage(entry.artwork)
            .requestModifier(AnyModifier.referer(referer))
            .resizable()
            .placeholder { ProgressView().tint(.white) }
            .scaledToFit()
            .scaleEffect(showing == entry.id ? scale : 1)
            .offset(showing == entry.id ? offset : .zero)
            .gesture(magnify.simultaneously(with: pan))
            .onTapGesture(count: 2) { toggleZoom() }
    }

    private var Close: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.body)
                .fontWeight(.semibold)
                .foregroundStyle(.white)
                .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
        }
        .buttonStyle(.plain)
        .glassEffect(.clear.interactive(), in: .circle)
        .accessibilityLabel("Close")
        .padding(dimensions.screenMargin)
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { scale = min(max($0.magnification, Layout.minScale), Layout.maxScale) }
            .onEnded { _ in settle() }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { if scale > Layout.minScale { offset = $0.translation } }
            .onEnded { _ in settle() }
    }

    private func toggleZoom() {
        withAnimation(Layout.settle) {
            scale = scale > Layout.minScale ? Layout.minScale : Layout.doubleTapScale
            offset = .zero
        }
    }

    private func settle() {
        guard scale <= Layout.minScale else { return }
        reset()
    }

    private func reset() {
        withAnimation(Layout.settle) {
            scale = Layout.minScale
            offset = .zero
        }
    }
}

extension DetailsCovers {
    typealias Cover = DetailsComposer.Series.Cover
}
