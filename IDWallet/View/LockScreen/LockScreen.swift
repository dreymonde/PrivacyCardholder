//
//  LockScreen.swift
//  IDWallet
//

import LocalAuthentication
import OSLog
import SwiftUI
import SQLiteData

/// Stays in the hierarchy while unlocked so that unlocking and relocking animate the same views
/// in both directions. While locked the user database is not attached, so the stack shown here is
/// a fixed set of placeholders that carries no information about the real cards. On unlock the
/// wallet below poses its real cards on the placeholders, see `LockedCardStackGeometry`, and the
/// placeholders that have a real card under them hand over to it.
struct LockScreen: View {
    static let relockHandoffDelay = LockedCardStackGeometry.lockTransitionDuration + 0.05
    static let walletRemovalDelay = relockHandoffDelay + 0.1

    var isUnlocked: Bool
    /// Each change starts an unlock, as a tap on the lock does.
    var unlockRequestCount: Int
    /// The wallet was deleted from the recovery screen.
    var didStartNewWallet: () -> Void

    @Dependency(\.defaultDatabase) var database
    @Dependency(\.transferReceiving) var transferReceiving
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.scenePhase) var scenePhase

    @State var isDismissed = false
    @State var walletCardCount = 0
    @State var isUnlocking = false
    @State var knobTurn = LockScreenKnobTurn(angle: .zero)
    @State var failedUnlockCount = 0
    @State var unlockAttempt = 0
    @State var unlockMethod = LockScreenUnlockMethod.passcode
    @State var problem: LockScreenProblem?
    @State var isConfirmingNewWallet: Bool
    @State var isShowingUnfinishedTransfer: Bool

    /// The method the button names whatever the device reports, for screens put straight into a
    /// state. Nil reads it from the device.
    private let fixedUnlockMethod: LockScreenUnlockMethod?

    /// The states past `isUnlocked` are for screens put straight into them, such as snapshots.
    init(
        isUnlocked: Bool,
        unlockRequestCount: Int = 0,
        didStartNewWallet: @escaping () -> Void = {},
        problem: LockScreenProblem? = nil,
        isConfirmingNewWallet: Bool = false,
        isShowingUnfinishedTransfer: Bool = false,
        unlockMethod: LockScreenUnlockMethod? = nil
    ) {
        self.isUnlocked = isUnlocked
        self.unlockRequestCount = unlockRequestCount
        self.didStartNewWallet = didStartNewWallet
        fixedUnlockMethod = unlockMethod
        _unlockMethod = State(initialValue: unlockMethod ?? .passcode)
        _problem = State(initialValue: problem)
        _isConfirmingNewWallet = State(initialValue: isConfirmingNewWallet)
        _isShowingUnfinishedTransfer = State(initialValue: isShowingUnfinishedTransfer)
    }

    private var areKeysUnavailable: Bool {
        problem == .keysUnavailable
    }

    private func readUnlockMethod() {
        unlockMethod = fixedUnlockMethod ?? .current()
    }

    var body: some View {
        GeometryReader { geometry in
            let metrics = LockScreenMetrics(size: geometry.size)
            ZStack(alignment: .topLeading) {
                title(metrics: metrics)
                placeholderStack(metrics: metrics)
                pocket(metrics: metrics)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!isDismissed)
        .accessibilityHidden(isDismissed)
        .background {
            if isDismissed {
                LockScreenCardCountObserver(cardCount: $walletCardCount)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isUnlocking) { _, isUnlocking in
            isUnlocking
        }
        .sensoryFeedback(.error, trigger: failedUnlockCount)
        .onChange(of: isUnlocked, initial: true) { _, isUnlocked in
            if isUnlocked {
                walletCardCount = currentCardCount()
                isDismissed = true
            } else {
                showLocked(animated: UIApplication.shared.applicationState != .background)
            }
        }
        .onAppear(perform: readUnlockMethod)
        .onChange(of: unlockRequestCount) {
            unlock()
        }
        .onChange(of: scenePhase) { _, scenePhase in
            guard scenePhase == .active else { return }
            readUnlockMethod()
        }
        .alert("Start a new wallet?", isPresented: $isConfirmingNewWallet) {
            Button("Delete and start over", role: .destructive, action: startNewWallet)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The cards on this iPhone will be deleted.")
        }
        .alert("Transfer didn't finish", isPresented: $isShowingUnfinishedTransfer) {
            Button("Transfer from another iPhone", action: transferFromAnotherIPhone)
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Send the cards again from the other iPhone.")
        }
    }

    private func title(metrics: LockScreenMetrics) -> some View {
        VStack(spacing: 6) {
            Text("Privacy Cardholder")
                .font(.system(size: 28, weight: .heavy))
                .tracking(-0.56)
                .foregroundStyle(Color(uiColor: AppPalette.primaryText))
            status
                .font(.system(size: 15))
                .animation(nil, value: isUnlocking)
            if areKeysUnavailable {
                Text("These cards were added on a different iPhone.")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(uiColor: AppPalette.secondaryText))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
        }
        .frame(width: metrics.size.width)
        .offset(y: metrics.titleTop)
        .opacity(isDismissed ? 0 : 1)
        .animation(
            isDismissed ? .easeOut(duration: 0.24) : .easeIn(duration: 0.2).delay(0.15),
            value: isDismissed
        )
    }

    @ViewBuilder
    private var status: some View {
        switch problem {
        case .keysUnavailable:
            Label("Cards can't be opened", systemImage: "exclamationmark.triangle.fill")
                .fontWeight(.semibold)
                .foregroundStyle(LockScreenPalette.warning)
        case .unlockFailed where !isUnlocking:
            Label("Couldn't unlock. Try again.", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(LockScreenPalette.warning)
        case .unlockFailed, nil:
            Text(isUnlocking ? "Unlocking…" : "Locked")
                .foregroundStyle(Color(uiColor: AppPalette.secondaryText))
        }
    }

    private func placeholderStack(metrics: LockScreenMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<LockedCardStackGeometry.placeholderCount, id: \.self) { index in
                let frame = metrics.stack.cardFrame(index: index)
                LockScreenPlaceholderCard(styleIndex: index)
                    .frame(width: frame.width, height: frame.height)
                    .scaleEffect(x: metrics.stack.horizontalScale(index: index), y: 1)
                    .offset(x: frame.minX, y: frame.minY + placeholderTravel(index: index, metrics: metrics))
                    .animation(pocketAnimation, value: isDismissed)
                    .opacity(placeholderOpacity(index: index))
                    .animation(placeholderHandoffAnimation(index: index), value: isDismissed)
            }
        }
        .saturation(areKeysUnavailable ? 0 : 1)
        .opacity(areKeysUnavailable ? 0.45 : 1)
    }

    private func hasWalletCard(index: Int) -> Bool {
        index < walletCardCount
    }

    /// Placeholders without a real card under them stay tucked in the pocket and leave with it.
    private func placeholderTravel(index: Int, metrics: LockScreenMetrics) -> CGFloat {
        guard isDismissed, !reduceMotion, !hasWalletCard(index: index) else {
            return 0
        }
        return metrics.pocketTravel
    }

    private func placeholderOpacity(index: Int) -> Double {
        guard isDismissed else {
            return 1
        }
        return hasWalletCard(index: index) || reduceMotion ? 0 : 1
    }

    /// The wallet's cards sit exactly under the placeholders when it appears, so the handover on
    /// unlock is instant. On lock the placeholders come back only once the wallet's cards have
    /// returned under them.
    private func placeholderHandoffAnimation(index: Int) -> Animation? {
        if reduceMotion {
            return .easeInOut(duration: 0.3)
        }
        guard !isDismissed, hasWalletCard(index: index) else {
            return nil
        }
        return .linear(duration: 0.01).delay(Self.relockHandoffDelay)
    }

    private func pocket(metrics: LockScreenMetrics) -> some View {
        let shakeAmplitude: CGFloat = reduceMotion ? 0 : 1
        return ZStack(alignment: .topLeading) {
            LockScreenPocket()
                .frame(width: metrics.size.width, height: metrics.pocketHeight)
                .offset(y: metrics.pocketTop)

            Button(action: unlock) {
                LockScreenTurnLock(knobTurn: knobTurn, showsWarning: areKeysUnavailable)
            }
            .buttonStyle(LockScreenPressableButtonStyle())
            .disabled(areKeysUnavailable)
            .accessibilityHidden(areKeysUnavailable)
            .accessibilityLabel(unlockMethod.title)
            .keyframeAnimator(initialValue: 0.0, trigger: failedUnlockCount) { content, shakeOffset in
                content.offset(x: shakeOffset * shakeAmplitude)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-9, duration: 0.06)
                    CubicKeyframe(8, duration: 0.08)
                    CubicKeyframe(-5, duration: 0.08)
                    CubicKeyframe(3, duration: 0.07)
                    CubicKeyframe(0, duration: 0.07)
                }
            }
            .offset(
                x: (metrics.size.width - LockScreenTurnLock.size.width) / 2,
                y: metrics.turnLockCenterY - LockScreenTurnLock.size.height / 2
            )

            if areKeysUnavailable {
                recoveryButtons(metrics: metrics)
            } else {
                Button(action: unlock) {
                    pocketButtonLabel(Label(unlockMethod.title, systemImage: unlockMethod.systemImage), style: .primary, metrics: metrics)
                }
                .buttonStyle(LockScreenPressableButtonStyle())
                .animation(.easeOut(duration: 0.15)) { content in
                    content.opacity(isUnlocking ? 0.4 : 1)
                }
                .offset(x: LockScreenMetrics.unlockButtonInset, y: metrics.unlockButtonTop)
            }
        }
        .disabled(isUnlocking)
        .offset(y: isDismissed && !reduceMotion ? metrics.pocketTravel : 0)
        .opacity(isDismissed && reduceMotion ? 0 : 1)
        .animation(pocketAnimation, value: isDismissed)
    }

    private func recoveryButtons(metrics: LockScreenMetrics) -> some View {
        VStack(spacing: 0) {
            Button(action: transferFromAnotherIPhone) {
                pocketButtonLabel(Text("Transfer from another iPhone"), style: .primary, metrics: metrics)
            }
            Button(action: unlock) {
                pocketButtonLabel(Text("Try again"), style: .secondary, metrics: metrics)
            }
            .padding(.top, LockScreenMetrics.recoveryButtonSpacing)
            .opacity(isUnlocking ? 0.4 : 1)
            Button {
                isConfirmingNewWallet = true
            } label: {
                Text("Start a new wallet")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LockScreenPalette.pocketWarning)
                    .frame(width: metrics.unlockButtonWidth, height: LockScreenMetrics.textButtonHeight)
            }
            .padding(.top, 4)
        }
        .buttonStyle(LockScreenPressableButtonStyle())
        .offset(x: LockScreenMetrics.unlockButtonInset, y: metrics.recoveryButtonsTop)
    }

    private func pocketButtonLabel(_ label: some View, style: LockScreenPocketButtonStyle, metrics: LockScreenMetrics) -> some View {
        label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(style == .primary ? LockScreenPalette.unlockButtonLabel : LockScreenPalette.pocketText)
            .frame(width: metrics.unlockButtonWidth, height: LockScreenMetrics.unlockButtonHeight)
            .background(
                style == .primary ? LockScreenPalette.unlockButtonBackground : LockScreenPalette.pocketSecondaryButtonBackground,
                in: .rect(cornerRadius: LockScreenMetrics.unlockButtonCornerRadius, style: .continuous)
            )
    }

    private func transferFromAnotherIPhone() {
        transferReceiving.start(overUnreadableWallet: areKeysUnavailable)
    }

    private func startNewWallet() {
        Task {
            await withErrorReporting {
                try await UserDatabase.deleteWallet(database: database)
            }
            problem = nil
            didStartNewWallet()
        }
    }

    /// A lock in the background removes the wallet straight away (see `ContentView`), so there are
    /// no cards to hand back to the placeholders and nobody to see the animation.
    private func showLocked(animated: Bool) {
        guard animated else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isDismissed = false
                isUnlocking = false
                knobTurn = LockScreenKnobTurn(angle: .zero)
            }
            return
        }
        isDismissed = false
        isUnlocking = false
        knobTurn = LockScreenKnobTurn(angle: .zero, delay: 0.05)
    }

    private func unlock() {
        guard !isUnlocking else { return }
        isUnlocking = true
        unlockAttempt += 1
        knobTurn = LockScreenKnobTurn(angle: .degrees(90))
        Task { [unlockAttempt] in
            await attachUserDatabase(attempt: unlockAttempt)
        }
    }

    /// On success `isUnlocking` stays set until the screen locks again, so the status line keeps
    /// reading "Unlocking…" while the screen hands off to the wallet.
    private func attachUserDatabase(attempt: Int) async {
        do {
            try await MasterDatabase.attachUserDatabase(database: database)
            problem = nil
        } catch DatabaseEncryption.Error.authenticationCancelled {
            resetUnlockControls()
            return
        } catch let error as DatabaseEncryption.Error where error.meansKeysUnusable {
            DatabaseEncryption.logger.error("The wallet's keys can't open it: \(String(describing: error), privacy: .public)")
            resetUnlockControls()
            problem = .keysUnavailable
            failedUnlockCount += 1
            return
        } catch {
            reportIssue(error)
            resetUnlockControls()
            if problem != .keysUnavailable {
                problem = .unlockFailed
            }
            failedUnlockCount += 1
            return
        }
        // The attached state reaches this screen through a database observation, which can
        // coalesce an attach with a lock that follows it, so the unlock may never arrive.
        try? await Task.sleep(for: .seconds(1))
        guard unlockAttempt == attempt, !isDismissed else { return }
        resetUnlockControls()
    }

    private func resetUnlockControls() {
        isUnlocking = false
        knobTurn = LockScreenKnobTurn(angle: .zero)
    }

    private func currentCardCount() -> Int {
        withErrorReporting {
            try database.read { db in
                try WalletCard.inWallet.fetchCount(db)
            }
        } ?? 0
    }

    private var pocketAnimation: Animation {
        if reduceMotion {
            return .easeInOut(duration: 0.3)
        }
        return isDismissed
            ? .timingCurve(
                LockedCardStackGeometry.transitionControlPoint1.x,
                LockedCardStackGeometry.transitionControlPoint1.y,
                LockedCardStackGeometry.transitionControlPoint2.x,
                LockedCardStackGeometry.transitionControlPoint2.y,
                duration: LockedCardStackGeometry.unlockTransitionDuration
            )
            : .timingCurve(0.2, 0.8, 0.3, 1, duration: LockedCardStackGeometry.lockTransitionDuration)
    }

}

private struct LockScreenCardCountObserver: View {
    @Binding var cardCount: Int

    @FetchOne(WalletCard.inWallet.count()) var observedCardCount = 0

    var body: some View {
        Color.clear
            .onChange(of: observedCardCount) { _, observedCardCount in
                cardCount = observedCardCount
            }
    }
}

enum LockScreenUnlockMethod {
    case faceID
    case touchID
    case opticID
    case passcode

    static func current() -> LockScreenUnlockMethod {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else {
            return .passcode
        }
        switch context.biometryType {
        case .faceID:
            return .faceID
        case .touchID:
            return .touchID
        case .opticID:
            return .opticID
        case .none:
            return .passcode
        @unknown default:
            return .passcode
        }
    }

    var title: String {
        switch self {
        case .faceID:
            "Unlock with Face ID"
        case .touchID:
            "Unlock with Touch ID"
        case .opticID:
            "Unlock with Optic ID"
        case .passcode:
            "Unlock with Passcode"
        }
    }

    /// What releases the wallet's key, as it reads within a sentence.
    var authenticationPhrase: String {
        switch self {
        case .faceID:
            "Face ID or your iPhone passcode"
        case .touchID:
            "Touch ID or your iPhone passcode"
        case .opticID:
            "Optic ID or your iPhone passcode"
        case .passcode:
            "your iPhone passcode"
        }
    }

    var systemImage: String {
        switch self {
        case .faceID:
            "faceid"
        case .touchID:
            "touchid"
        case .opticID:
            "opticid"
        case .passcode:
            "lock.fill"
        }
    }
}

/// Why the lock screen can't simply unlock.
enum LockScreenProblem: Equatable {
    /// The last unlock failed for a reason trying again may fix.
    case unlockFailed
    /// The wallet is here but its keys are not, or no longer work, so its cards can't be opened on
    /// this iPhone.
    case keysUnavailable
}

private enum LockScreenPocketButtonStyle {
    case primary
    case secondary
}

private struct LockScreenMetrics {
    static let unlockButtonInset: CGFloat = 32
    static let unlockButtonHeight: CGFloat = 52
    static let unlockButtonCornerRadius: CGFloat = 14
    static let recoveryButtonSpacing: CGFloat = 10
    static let textButtonHeight: CGFloat = 44

    var size: CGSize

    var stack: LockedCardStackGeometry { LockedCardStackGeometry(size: size) }
    var pocketTop: CGFloat { stack.pocketTop }
    var pocketHeight: CGFloat { size.height - pocketTop }
    var pocketTravel: CGFloat { pocketHeight + 40 }
    var turnLockCenterY: CGFloat { pocketTop + LockScreenPocketShape.dipDepth }
    var titleTop: CGFloat { size.height * 0.355 }
    var unlockButtonTop: CGFloat { size.height - 96 }
    var unlockButtonWidth: CGFloat { size.width - Self.unlockButtonInset * 2 }
    /// The recovery buttons end where the unlock button ends.
    var recoveryButtonsTop: CGFloat {
        unlockButtonTop - Self.unlockButtonHeight - Self.recoveryButtonSpacing - 4 - Self.textButtonHeight
    }
}

/// Warm silvers and graphite in light mode; dark mode keeps the original cool ones.
private enum LockScreenPalette {
    static let plateLight = color(light: 0xF4F2ED, dark: 0xF7F7F9)
    static let plateDark = color(light: 0xABA79F, dark: 0xA7A7AD)
    static let plateShadow = Color(
        uiColor: UIColor(
            light: UIColor(red: 18 / 255, green: 14 / 255, blue: 10 / 255, alpha: 0.35),
            dark: UIColor.black.withAlphaComponent(0.35)
        )
    )
    static let knobEdgeLeading = color(light: 0xA6A29A, dark: 0xA3A3A9)
    static let knobHighlight = color(light: 0xF6F4EF, dark: 0xF7F7F9)
    static let knobEdgeTrailing = color(light: 0xB8B4AC, dark: 0xB6B6BC)
    static let rimEdge = color(light: 0x8F8A81, dark: 0x8E8E93)
    static let rimCenter = color(light: 0xC9C4BA, dark: 0xC7C7CC)
    static let pocketStops: [Gradient.Stop] = [
        .init(color: color(light: 0x47433F, dark: 0x45474D), location: 0),
        .init(color: color(light: 0x2D2A27, dark: 0x2B2C31), location: 0.36),
        .init(color: color(light: 0x1B1917, dark: 0x191A1E), location: 0.74),
        .init(color: color(light: 0x12110F, dark: 0x101114), location: 1),
    ]
    static let unlockButtonBackground = color(light: 0xEEECE7, dark: 0xE5E5EA)
    static let unlockButtonLabel = color(light: 0x19191D, dark: 0x1C1C1E)
    /// On the pocket, which is dark in both appearances.
    static let pocketText = color(light: 0xF2F0EB, dark: 0xF2F2F7)
    static let pocketSecondaryButtonBackground = Color.white.opacity(0.12)
    static let pocketWarning = color(light: 0xFF7A6E, dark: 0xFF6961)
    static let warning = Color(uiColor: AppPalette.warning)
    /// On the lock's plate, which is light in both appearances.
    static let plateWarning = Color(uiColor: HEXColor(hex: 0xC4271D).uiColor)

    private static func color(light: UInt, dark: UInt) -> Color {
        Color(uiColor: UIColor(light: HEXColor(hex: light).uiColor, dark: HEXColor(hex: dark).uiColor))
    }
}

private struct LockScreenPlaceholderCard: View {
    var styleIndex: Int

    var body: some View {
        let gradient = LockedCardPlaceholderStyle.gradient(index: styleIndex)
        let shape = RoundedRectangle(
            cornerRadius: WalletCardStackConfiguration().cardCornerRadius,
            style: .circular
        )
        shape
            .fill(
                LinearGradient(
                    colors: [
                        Color(uiColor: gradient.start),
                        Color(uiColor: gradient.end),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                shape.strokeBorder(
                    Color(uiColor: LockedCardPlaceholderStyle.borderColor),
                    lineWidth: LockedCardPlaceholderStyle.borderWidth
                )
            }
    }
}

private struct LockScreenPocketShape: Shape {
    static let dipDepth: CGFloat = 16

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLines(Self.topEdgePoints(in: rect))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }

    static func topEdgePoints(in rect: CGRect) -> [CGPoint] {
        let segmentCount = 48
        return (0...segmentCount).map { segment in
            let progress = CGFloat(segment) / CGFloat(segmentCount)
            return CGPoint(
                x: rect.minX + rect.width * progress,
                y: rect.minY + dipDepth * (1 - cos(2 * .pi * progress)) / 2
            )
        }
    }
}

private struct LockScreenPocket: View {
    static let rimThickness: CGFloat = 2

    var body: some View {
        ZStack(alignment: .top) {
            LockScreenPocketShape()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: LockScreenPalette.rimEdge, location: 0),
                            .init(color: LockScreenPalette.rimCenter, location: 0.5),
                            .init(color: LockScreenPalette.rimEdge, location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

            ZStack {
                LinearGradient(stops: LockScreenPalette.pocketStops, startPoint: .top, endPoint: .bottom)
                Canvas { context, size in
                    var x: CGFloat = 0
                    while x < size.width {
                        context.fill(
                            Path(CGRect(x: x, y: 0, width: 2, height: size.height)),
                            with: .color(.white.opacity(0.014))
                        )
                        x += 5
                    }
                }
            }
            .clipShape(LockScreenPocketShape())
            .padding(.top, Self.rimThickness)
        }
    }
}

struct LockScreenKnobTurn: Equatable {
    var angle: Angle
    var delay: TimeInterval = 0
}

private struct LockScreenTurnLock: View {
    static let size = CGSize(width: 116, height: 74)
    static let knobSize = CGSize(width: 28, height: 52)

    /// The knob animates its own turns, so that the pocket's animation, which the knob moves
    /// with, does not take over the turn's timing.
    var knobTurn: LockScreenKnobTurn
    /// In place of the knob: the lock can't be turned.
    var showsWarning = false

    private static let turnAnimation = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.3)

    var body: some View {
        let plate = RoundedRectangle(cornerRadius: 19, style: .continuous)
        ZStack {
            plate
                .fill(
                    LinearGradient(
                        colors: [LockScreenPalette.plateLight, LockScreenPalette.plateDark],
                        startPoint: UnitPoint(x: 0.33, y: 0.03),
                        endPoint: UnitPoint(x: 0.67, y: 0.97)
                    )
                )
                .overlay {
                    plate.strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.85), location: 0),
                                .init(color: .white.opacity(0), location: 0.12),
                                .init(color: .black.opacity(0), location: 0.85),
                                .init(color: .black.opacity(0.16), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.5
                    )
                }
                .shadow(color: LockScreenPalette.plateShadow, radius: 10, y: 8)

            if showsWarning {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(LockScreenPalette.plateWarning)
            } else {
                knob
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(plate)
    }

    private var knob: some View {
        Capsule()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: LockScreenPalette.knobEdgeLeading, location: 0),
                            .init(color: LockScreenPalette.knobHighlight, location: 0.45),
                            .init(color: LockScreenPalette.knobEdgeTrailing, location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: Self.knobSize.width, height: Self.knobSize.height)
                .rotationEffect(knobTurn.angle)
                .animation(Self.turnAnimation.delay(knobTurn.delay), value: knobTurn)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 3)
    }
}

private struct LockScreenPressableButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .animation(.spring(duration: 0.2)) { content in
                content.scaleEffect(configuration.isPressed ? 0.97 : 1)
            }
    }
}

#Preview {
    let _ = prepareLockedDependenciesForPreviews()
    LockScreen(isUnlocked: false)
        .background(Color(uiColor: AppPalette.background))
}
