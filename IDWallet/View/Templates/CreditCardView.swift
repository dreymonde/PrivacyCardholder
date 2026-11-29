import SwiftUI

/// What a drawn payment card shows, dimmed, in place of details it doesn't have yet.
struct CreditCardPlaceholders {
    var bankName = "Bank"
    var cardNumber = "0000 0000 0000 0000"
    var cardholderName = "CARDHOLDER"
    var expirationDate = "MM/YY"
    var cvv = "000"
    /// A number still being typed, grouped as typed. It stands at the start of `cardNumber`,
    /// undimmed, until the template holds a whole number.
    var typedCardNumber = ""

    static let opacity = 0.35
}

struct CreditCardView: View {
    let template: WalletCreditCardTemplate
    /// Nil leaves a missing detail's place empty.
    var placeholders: CreditCardPlaceholders?

    private var textColor: Color {
        Color(uiColor: template.textColor.uiColor)
    }

    private var cardNumberText: Text {
        let numberColor = textColor.opacity(0.9)
        if let cardNumber = template.paymentCardNumber {
            return Text(cardNumber.formatted()).foregroundStyle(numberColor)
        }
        let typed = placeholders?.typedCardNumber ?? ""
        let remainder = String((placeholders?.cardNumber ?? "").dropFirst(typed.count))
        return Text(typed).foregroundStyle(numberColor)
            + Text(remainder).foregroundStyle(numberColor.opacity(CreditCardPlaceholders.opacity))
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / 220
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [template.primaryColor.color, template.secondaryColor.color],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2 * scale) {
                            Text(template.bankName ?? placeholders?.bankName ?? "")
                                .font(.system(size: 18 * scale, weight: .bold))
                                .foregroundStyle(textColor)
                                .opacity(template.bankName == nil ? CreditCardPlaceholders.opacity : 1)
                            Text((template.cardSubtitle ?? ""))
                                .font(.system(size: 11 * scale, weight: .medium))
                                .foregroundStyle(textColor.opacity(0.7))
                        }
                        Spacer()
                        CardIssuerView(template: template, scale: scale)
                    }
                    .padding(.top, 12 * scale)
                    .padding(.horizontal, 24 * scale)

                    Spacer()

                    cardNumberText
                        .font(.system(size: 20 * scale, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 24 * scale)

                    Spacer()

                    VStack(alignment: .leading, spacing: 2 * scale) {
                        Text(template.cardholderName ?? placeholders?.cardholderName ?? "")
                            .font(.system(size: 13 * scale, weight: .semibold))
                            .foregroundStyle(textColor)
                            .opacity(template.cardholderName == nil ? CreditCardPlaceholders.opacity : 1)
                    }
                    .padding(.bottom, 20 * scale)
                    .padding(.horizontal, 24 * scale)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\((template.bankName ?? "")) \((template.cardSubtitle ?? "")) card, \((template.cardholderName ?? ""))")
    }
}

struct CreditCardBackView: View {
    let template: WalletCreditCardTemplate
    /// Nil leaves a missing detail's place empty.
    var placeholders: CreditCardPlaceholders?

    private var textColor: Color {
        Color(uiColor: template.textColor.uiColor)
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / 220
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [template.secondaryColor.color, template.primaryColor.color],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                VStack(alignment: .leading, spacing: 0) {
                    // Magnetic stripe
                    Color.black
                        .frame(height: 44 * scale)
                        .padding(.top, 24 * scale)
                        .opacity(0.3)

                    Spacer()

                    // Signature panel + CVV
                    HStack(spacing: 0) {
                        Color.white.opacity(0.1)

                        Color.black.opacity(0.1)
                            .frame(width: 0.5 * scale)

                        ZStack {
                            Color.white.opacity(0.85)
                            VStack(spacing: 1 * scale) {
                                Text("CVV")
                                    .font(.system(size: 7 * scale, weight: .medium))
                                    .foregroundStyle(Color.gray)
                                Text(template.cvv ?? placeholders?.cvv ?? "")
                                    .font(.system(size: 14 * scale, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.black)
                                    .opacity(template.cvv == nil ? CreditCardPlaceholders.opacity : 1)
                            }
                        }
                        .frame(width: 52 * scale)
                    }
                    .frame(height: 36 * scale)
                    .clipShape(RoundedRectangle(cornerRadius: 8 * scale))
                    .padding(.horizontal, 24 * scale)

                    Spacer()

                    HStack(alignment: .bottom) {
                        CardIssuerView(template: template, scale: scale)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2 * scale) {
                            Text("EXP")
                                .font(.system(size: 9 * scale, weight: .medium))
                                .foregroundStyle(textColor.opacity(0.6))
                            Text(template.expirationDate ?? placeholders?.expirationDate ?? "")
                                .font(.system(size: 13 * scale, weight: .semibold))
                                .foregroundStyle(textColor)
                                .opacity(template.expirationDate == nil ? CreditCardPlaceholders.opacity : 1)
                        }
                    }
                    .padding(.bottom, 20 * scale)
                    .padding(.horizontal, 24 * scale)
                    .padding(.trailing, 8 * scale)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\((template.bankName ?? "")) \((template.cardSubtitle ?? "")) card back")
    }
}

extension HEXColorAsset {
    var color: Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? self.darkMode.uiColor : self.lightMode.uiColor
        })
    }
}

/// The network's logo as a drawn payment card shows it.
struct CardIssuerView: View {
    let template: WalletCreditCardTemplate
    let scale: CGFloat

    private var textColor: Color {
        Color(uiColor: template.textColor.uiColor)
    }

    @ViewBuilder var body: some View {
        switch template.issuer {
        case .visa:
            switch template.issuerLogoMode {
            case .fullColor:
                Image.resampled("visa", to: CGSize(width: 60, height: 40))
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(width: 60, height: 40)
            case .monochrome:
                Image.resampled("visa", to: CGSize(width: 60, height: 40))
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: 60, height: 40)
                    .foregroundStyle(textColor)
            }
        case .mastercard:
            switch template.issuerLogoMode {
            case .fullColor:
                HStack(spacing: -12 * scale) {
                    Circle()
                        .fill(Color(red: 0.93, green: 0.16, blue: 0.22).opacity(0.9))
                        .frame(width: 32 * scale, height: 32 * scale)
                    Circle()
                        .fill(Color(red: 1.0, green: 0.6, blue: 0.0).opacity(0.7))
                        .frame(width: 32 * scale, height: 32 * scale)
                }
            case .monochrome:
                HStack(spacing: -12 * scale) {
                    Circle()
                        .fill(Color(white: 0.42))
                        .overlay(
                            Circle().strokeBorder(
                                AngularGradient(
                                    stops: [
                                        .init(color: Color(white: 0.45), location: 0.0),
                                        .init(color: Color(white: 0.95), location: 0.25),
                                        .init(color: Color(white: 0.55), location: 0.5),
                                        .init(color: Color(white: 1.0), location: 0.75),
                                        .init(color: Color(white: 0.45), location: 1.0),
                                    ],
                                    center: .center
                                ),
                                lineWidth: 1.0 * scale
                            )
                        )
                        .frame(width: 32 * scale, height: 32 * scale)
                    Circle()
                        .fill(Color(white: 0.82))
                        .overlay(
                            Circle().strokeBorder(
                                AngularGradient(
                                    stops: [
                                        .init(color: Color(white: 0.55), location: 0.0),
                                        .init(color: Color(white: 1.0), location: 0.25),
                                        .init(color: Color(white: 0.65), location: 0.5),
                                        .init(color: Color(white: 0.95), location: 0.75),
                                        .init(color: Color(white: 0.55), location: 1.0),
                                    ],
                                    center: .center
                                ),
                                lineWidth: 1.0 * scale
                            )
                        )
                        .frame(width: 32 * scale, height: 32 * scale)
                        .opacity(0.8)
                }
            }
        case .amex:
            switch template.issuerLogoMode {
            case .fullColor:
                Image.resampled("amex", to: CGSize(width: 40, height: 40))
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(width: 40, height: 40)
            case .monochrome:
                Image.resampled("amex-monochrome", to: CGSize(width: 40, height: 40))
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .foregroundStyle(textColor)
            }
        case .discover:
            switch template.issuerLogoMode {
            case .fullColor:
                Image.resampled("discover", to: CGSize(width: 80, height: 36))
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(width: 80, height: 36)
            case .monochrome:
                Image.resampled("discover", to: CGSize(width: 80, height: 36))
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: 80, height: 36)
                    .foregroundStyle(textColor)
            }
        case .jcb:
            Image.resampled(template.issuerLogoMode == .fullColor ? "jcb" : "jcb-metallic", to: CGSize(width: 52, height: 39))
                .renderingMode(.original)
                .scaledToFit()
                .frame(width: 52, height: 39)
        case .unionpay:
            switch template.issuerLogoMode {
            case .fullColor:
                Image.resampled("unionpay", to: CGSize(width: 50, height: 40))
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(width: 50, height: 40)
            case .monochrome:
                Image.resampled("unionpay", to: CGSize(width: 50, height: 40))
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(width: 50, height: 40)
                    .grayscale(1.0)
                    .opacity(0.8)
            }
        case .unknown:
            EmptyView()
        }
    }
}

private let _previewTemplate = WalletCreditCardTemplate(
    bankName: "N26",
    cardSubtitle: "debit",
    primaryColor: .init(universal: .init(.systemGray)),
    secondaryColor: .init(universal: .init(.black)),
    paymentCardNumber: .init(rawValue: "4242424242424242"),
    cardholderName: "JOHN APPLE",
    expirationDate: "05/31",
    cvv: "444",
    issuer: .mastercard,
    issuerLogoMode: .monochrome
)

#Preview("Front") {
    CreditCardView(template: _previewTemplate)
        .aspectRatio(1.568, contentMode: .fit)
        .cornerRadius(16)
        .padding()
        .background(Color(uiColor: .systemGroupedBackground))
}

#Preview("Back") {
    CreditCardBackView(template: _previewTemplate)
        .aspectRatio(1.568, contentMode: .fit)
        .cornerRadius(16)
        .padding()
        .background(Color(uiColor: .systemGroupedBackground))
}
