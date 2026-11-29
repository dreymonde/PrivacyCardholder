//
//  WalletCardStackAlertPresenter.swift
//  IDWallet
//

import SwiftUI

struct WalletCardStackAlertPresenter {
    typealias Alert = WalletCardStackToastState
    
    var show: @MainActor (Alert) -> Void

    @MainActor
    func callAsFunction(_ message: Alert) {
        show(message)
    }
}

private struct WalletCardStackAlertPresenterKey: EnvironmentKey {
    static let defaultValue = WalletCardStackAlertPresenter { _ in }
}

extension EnvironmentValues {
    var walletCardStackAlertPresenter: WalletCardStackAlertPresenter {
        get { self[WalletCardStackAlertPresenterKey.self] }
        set { self[WalletCardStackAlertPresenterKey.self] = newValue }
    }
}

extension View {
    /// `toast` is on screen from the start, without animation, and stays until another one
    /// replaces it.
    func walletCardStackAlerts(showing toast: WalletCardStackToastState? = nil) -> some View {
        modifier(WalletCardStackAlertPresenterModifier(toast: toast))
    }
}

private struct WalletCardStackAlertPresenterModifier: ViewModifier {
    @State private var toast: WalletCardStackToastState?
    @State private var dismissTask: Task<Void, Never>?

    init(toast: WalletCardStackToastState?) {
        _toast = State(initialValue: toast)
    }

    func body(content: Content) -> some View {
        content
            .environment(
                \.walletCardStackAlertPresenter,
                WalletCardStackAlertPresenter(show: showToast)
            )
            .overlay(alignment: .top) {
                if let toast {
                    WalletCardStackToastView(toast: toast)
                        .padding(.horizontal, 20)
                        .transition(.blurReplace)
                        .zIndex(20_000)
                        .allowsHitTesting(false)
                }
            }
            .onDisappear {
                dismissTask?.cancel()
            }
    }

    @MainActor
    private func showToast(alert: WalletCardStackToastState) {
        dismissTask?.cancel()

        withAnimation(.smooth(duration: 0.28, extraBounce: 0)) {
            toast = alert
        }

        dismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else {
                return
            }

            withAnimation(.smooth(duration: 0.24, extraBounce: 0)) {
                toast = nil
            }
        }
    }
}

struct WalletCardStackToastState: Equatable {
    let message: String
    let systemSymbol: String
    
    static func copySymbol(_ message: String) -> Self {
        Self(message: message, systemSymbol: "doc.on.doc.fill")
    }
}

struct WalletCardStackToastView: View {
    let toast: WalletCardStackToastState

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.systemSymbol)
                .font(.title3.weight(.medium))
            Text(toast.message)
                .font(.headline.weight(.regular))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(.white)
        .frame(height: 40)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .circular)
                .fill(Color(red: 0.02, green: 0.75, blue: 0.32))
        )
        .shadow(color: .black.opacity(0.12), radius: 20, y: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(toast.message))
    }
}
