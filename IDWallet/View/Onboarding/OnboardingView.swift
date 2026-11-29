//
//  OnboardingView.swift
//  IDWallet
//

import SwiftUI

/// What a first launch shows before the wallet: what Privacy Cardholder is for and how it keeps
/// cards private, a line each.
struct OnboardingView: View {
    var getStarted: () -> Void
    var transferFromAnotherIPhone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed: Bool

    /// - Parameter animatesAppearance: Whether the cards fan out and the text comes in on first
    ///   appearance. Off, the screen starts in its final state.
    init(animatesAppearance: Bool = true, getStarted: @escaping () -> Void, transferFromAnotherIPhone: @escaping () -> Void) {
        self.getStarted = getStarted
        self.transferFromAnotherIPhone = transferFromAnotherIPhone
        _isRevealed = State(initialValue: !animatesAppearance)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear
                    .aspectRatio(OnboardingHero.size.width / OnboardingHero.size.height, contentMode: .fit)
                    .frame(maxWidth: OnboardingHero.size.width)
                    .overlay {
                        GeometryReader { proxy in
                            OnboardingHero(isRevealed: isRevealed, reduceMotion: reduceMotion)
                                .scaleEffect(proxy.size.width / OnboardingHero.size.width, anchor: .topLeading)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(spacing: 24) {
                    Text("Privacy Cardholder")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.68)
                        .foregroundStyle(Color(AppPalette.primaryText))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 18) {
                        OnboardingFeature(
                            symbolName: "person.text.rectangle",
                            title: "All your cards in one place",
                            text: "Scan IDs, passports, licences and payment cards, and keep them at hand wherever you go."
                        )
                        OnboardingFeature(
                            symbolName: "lock",
                            title: "Protected by the Secure Enclave",
                            text: "Cards and their photos are encrypted on this iPhone, and only you can unlock them."
                        )
                        OnboardingFeature(
                            symbolName: "icloud.slash",
                            title: "Not in iCloud or backups",
                            text: "Nothing is uploaded. To move your cards to another iPhone, transfer them from Settings."
                        )
                        OnboardingFeature(
                            symbolName: "chevron.left.forwardslash.chevron.right",
                            title: "Free, private and open source",
                            text: "No ads, no tracking, and no data collected or shared. The source code is open for review."
                        )
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 12)
                .opacity(isRevealed ? 1 : 0)
                .offset(y: isRevealed || reduceMotion ? 0 : 16)
                .animation(.easeOut(duration: 0.5).delay(0.35), value: isRevealed)
            }
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                ProminentButton(title: "Get started", action: getStarted)
                Button(action: transferFromAnotherIPhone) {
                    Text("Transfer from another iPhone")
                        .font(.system(size: 15, weight: .semibold))
                        .underline()
                        .foregroundStyle(Color(AppPalette.primaryText))
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .background(Color(AppPalette.background))
            .opacity(isRevealed ? 1 : 0)
            .animation(.easeOut(duration: 0.4).delay(0.55), value: isRevealed)
        }
        .background(Color(AppPalette.background))
        .onAppear {
            isRevealed = true
        }
    }
}

/// Cards of each kind fanned out like a hand, a lock in front where they meet. Drawn at `size`
/// and scaled down to fit narrower screens. Unrevealed, the cards lie stacked and the lock is
/// hidden; revealing fans them out one after another and then puts the lock up.
private struct OnboardingHero: View {
    static let size = CGSize(width: 390, height: 184)
    private static let cardSize = CGSize(width: 168, height: 106)
    private static let lockSize: CGFloat = 68
    /// Where the cards' bottom edges meet, from the top.
    private static let pivotY: CGFloat = 144

    private static let fan: [(type: AddCardType, angle: Double, x: CGFloat)] = [
        (.passport, -24, -40),
        (.identity, -8, -14),
        (.payment, 8, 14),
        (.drivingLicence, 24, 40),
    ]

    var isRevealed: Bool
    var reduceMotion: Bool

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(Array(Self.fan.enumerated()), id: \.offset) { index, card in
                let isFanned = isRevealed || reduceMotion
                OnboardingCardIllustration(type: card.type, styleIndex: index + 1)
                    .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                    .rotationEffect(.degrees(isFanned ? card.angle : 0), anchor: .bottom)
                    .offset(x: isFanned ? card.x : 0, y: Self.pivotY - Self.cardSize.height - (isFanned ? 0 : -24))
                    .opacity(isRevealed ? 1 : 0)
                    .animation(.spring(duration: 0.7, bounce: 0.3).delay(0.08 * Double(index)), value: isRevealed)
            }
            Image(systemName: "lock.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color(AppPalette.primaryText))
                .frame(width: Self.lockSize, height: Self.lockSize)
                .background(Color(AddCardPalette.surface), in: Circle())
                .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
                .scaleEffect(isRevealed || reduceMotion ? 1 : 0.4)
                .opacity(isRevealed ? 1 : 0)
                .offset(y: Self.pivotY - Self.lockSize / 2 - 6)
                .animation(.spring(duration: 0.5, bounce: 0.45).delay(0.4), value: isRevealed)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }
}

/// The abstract drawing of a card type that "Add a card" shows, in the colors of the lock
/// screen's placeholder cards.
private struct OnboardingCardIllustration: UIViewRepresentable {
    var type: AddCardType
    var styleIndex: Int

    func makeUIView(context: Context) -> OnboardingCardView {
        OnboardingCardView(type: type, styleIndex: styleIndex, cornerRadius: 12)
    }

    func updateUIView(_ uiView: OnboardingCardView, context: Context) {}
}

private final class OnboardingCardView: UIView {
    private static let lightColors = AddCardTypeColors(
        fill: .clear,
        ink: HEXColor(hex: 0x6B665E).uiColor,
        bar: UIColor.black.withAlphaComponent(0.08),
        edge: .clear
    )
    private static let darkColors = AddCardTypeColors(
        fill: .clear,
        ink: UIColor(white: 0.68, alpha: 1),
        bar: UIColor.white.withAlphaComponent(0.1),
        edge: .clear
    )

    override class var layerClass: AnyClass {
        CAGradientLayer.self
    }

    private var gradientLayer: CAGradientLayer {
        layer as! CAGradientLayer
    }

    private let type: AddCardType
    private let styleIndex: Int
    private let cornerRadius: CGFloat
    private var cardView: AddCardTypeCardView?

    init(type: AddCardType, styleIndex: Int, cornerRadius: CGFloat) {
        self.type = type
        self.styleIndex = styleIndex
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 1)
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.borderWidth = LockedCardPlaceholderStyle.borderWidth
        updateColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateColors))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cardView?.frame = bounds
    }

    /// The drawing's strokes are layers, which keep the colors they were given, so a change of
    /// appearance draws the card again.
    @objc private func updateColors() {
        let gradient = LockedCardPlaceholderStyle.gradient(index: styleIndex)
        gradientLayer.colors = [
            gradient.start.resolvedColor(with: traitCollection).cgColor,
            gradient.end.resolvedColor(with: traitCollection).cgColor,
        ]
        layer.borderColor = LockedCardPlaceholderStyle.borderColor.cgColor

        cardView?.removeFromSuperview()
        let colors = traitCollection.userInterfaceStyle == .dark ? Self.darkColors : Self.lightColors
        let cardView = AddCardTypeCardView(type: type, cornerRadius: cornerRadius, showsLabels: false, colors: colors)
        addSubview(cardView)
        self.cardView = cardView
        setNeedsLayout()
    }
}

private struct OnboardingFeature: View {
    var symbolName: String
    var title: String
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbolName)
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Color(AppPalette.primaryText))
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color(AppPalette.primaryText))
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color(AppPalette.secondaryText))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview {
    OnboardingView(getStarted: {}, transferFromAnotherIPhone: {})
}
