//
//  PassportPhotoPageView.swift
//  IDWallet
//

import SwiftUI

/// A passport's photo page drawn from its template, for a passport that has no photo of it. Laid
/// out on the page's 125 × 88 mm, at 370 points wide, and scaled to fit.
struct PassportPhotoPageView: View {
    static let aspectRatio: CGFloat = 125 / 88
    private static let referenceSize = CGSize(width: 370, height: 370 / aspectRatio)

    let template: WalletPassportTemplate

    private var inkColor: Color {
        template.textColor.color
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / Self.referenceSize.width, proxy.size.height / Self.referenceSize.height)

            ZStack {
                PassportPageBackground(template: template, scale: scale)

                VStack(alignment: .leading, spacing: 0) {
                    header(scale: scale)
                        .padding(.bottom, 8 * scale)

                    HStack(alignment: .top, spacing: 14 * scale) {
                        PassportPortraitPlaceholder(scale: scale, color: inkColor)
                            .frame(width: 84 * scale, height: 108 * scale)
                        fields(scale: scale)
                    }

                    Spacer(minLength: 0)

                    machineReadableZone(scale: scale)
                }
                .padding(.top, 12 * scale)
                .padding(.horizontal, 14 * scale)
                .padding(.bottom, 8 * scale)
                .frame(width: Self.referenceSize.width * scale, height: Self.referenceSize.height * scale)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Passport \(template.passportNumber ?? ""), \(fullName)")
        .background(.white)
    }

    private var fullName: String {
        [template.givenNames, template.surname].compactMap { $0 }.joined(separator: " ")
    }

    private func header(scale: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6 * scale) {
            Text(verbatim: (template.issuingCountry?.localizedName ?? "").uppercased() + " " + (template.issuingCountry?.emojiFlag ?? ""))
                .font(.system(size: 11 * scale, weight: .heavy))
                .foregroundStyle(inkColor.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 8 * scale)
            Text("PASSPORT")
                .font(.system(size: 11 * scale, weight: .heavy))
                .foregroundStyle(template.primaryColor.color.opacity(0.85))
        }
    }

    private func fields(scale: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4 * scale) {
            HStack(alignment: .top, spacing: 14 * scale) {
                PassportLabeledValue(label: "Type", value: "P", scale: scale, color: inkColor)
                PassportLabeledValue(label: "Code", value: template.issuingCountry?.documentCode ?? "", scale: scale, color: inkColor)
                PassportLabeledValue(label: "Passport number", value: (template.passportNumber ?? "").uppercased(), scale: scale, color: inkColor, isNumber: true)
            }
            PassportLabeledValue(label: "Surname", value: (template.surname ?? "").uppercased(), scale: scale, color: inkColor)
            PassportLabeledValue(label: "Given names", value: (template.givenNames ?? "").uppercased(), scale: scale, color: inkColor)
            Grid(alignment: .topLeading, horizontalSpacing: 14 * scale, verticalSpacing: 4 * scale) {
                GridRow {
                    PassportLabeledValue(label: "Nationality", value: template.nationality?.documentCode ?? "", scale: scale, color: inkColor)
                    PassportLabeledValue(label: "Sex", value: (template.sex ?? "").uppercased(), scale: scale, color: inkColor)
                    PassportLabeledValue(label: "Date of birth", value: template.dateOfBirth?.formatted() ?? "", scale: scale, color: inkColor)
                }
                GridRow {
                    PassportLabeledValue(label: "Place of birth", value: (template.placeOfBirth ?? "").uppercased(), scale: scale, color: inkColor)
                        .gridCellColumns(2)
                    PassportLabeledValue(label: "Date of issue", value: template.dateOfIssue?.formatted() ?? "", scale: scale, color: inkColor)
                }
                GridRow {
                    PassportLabeledValue(label: "Authority", value: (template.authority ?? "").uppercased(), scale: scale, color: inkColor)
                        .gridCellColumns(2)
                    PassportLabeledValue(label: "Date of expiry", value: template.dateOfExpiry?.formatted() ?? "", scale: scale, color: inkColor)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func machineReadableZone(scale: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3 * scale) {
            ForEach(PassportPrintedLines(template: template).lines, id: \.self) { line in
                Text(verbatim: line)
                    .font(.system(size: 12.5 * scale, weight: .medium, design: .monospaced))
                    .foregroundStyle(inkColor.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .padding(.vertical, 6 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The two lines a passport with these details would print, generated from the template with
/// their check digits. The lines a scan read are never drawn.
struct PassportPrintedLines {
    let lines: [String]

    init(template: WalletPassportTemplate) {
        func field(_ value: String?, length: Int) -> String {
            let characters = (value ?? "")
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .uppercased()
                .map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "<" }
            return String(String(characters).prefix(length)).padding(toLength: length, withPad: "<", startingAt: 0)
        }
        func date(_ day: Day?) -> String {
            guard let day, let match = day.string.wholeMatch(of: #/(\d{2})-(\d{2})-\d{2}(\d{2})/#) else {
                return "<<<<<<"
            }
            return "\(match.3)\(match.2)\(match.1)"
        }
        func withCheckDigit(_ value: String) -> String {
            value + String(PassportMachineReadableZone.checkDigit(of: value))
        }

        let name = field(template.surname, length: 39).replacingOccurrences(of: #"<+$"#, with: "", options: .regularExpression)
            + "<<" + field(template.givenNames, length: 39)
        let firstLine = "P<" + field(template.issuingCountry?.documentCode, length: 3) + field(name, length: 39)

        let number = withCheckDigit(field(template.passportNumber, length: 9))
        let birth = withCheckDigit(date(template.dateOfBirth))
        let sex = switch template.sex?.uppercased() {
        case "M": "M"
        case "F": "F"
        default: "<"
        }
        let expiry = withCheckDigit(date(template.dateOfExpiry))
        let personalNumber = withCheckDigit(field(template.personalNumber, length: 14))
        let composite = PassportMachineReadableZone.checkDigit(of: number + birth + expiry + personalNumber)
        let secondLine = number + field(template.nationality?.documentCode, length: 3) + birth + sex + expiry + personalNumber + String(composite)

        lines = [firstLine, secondLine]
    }
}

private struct PassportPageBackground: View {
    let template: WalletPassportTemplate
    let scale: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [template.primaryColor.color.opacity(0.22), Color.white.opacity(0.95), template.secondaryColor.color.opacity(0.24)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let step = 9 * scale
                guard step > 0 else {
                    return
                }
                var path = Path()
                stride(from: 0, through: size.height, by: step).forEach { offset in
                    path.move(to: CGPoint(x: 0, y: offset))
                    path.addCurve(
                        to: CGPoint(x: size.width, y: offset),
                        control1: CGPoint(x: size.width * 0.3, y: offset - step * 1.6),
                        control2: CGPoint(x: size.width * 0.7, y: offset + step * 1.6)
                    )
                }
                context.stroke(path, with: .color(template.primaryColor.color), lineWidth: 0.5 * scale)
            }
            .opacity(0.18)

            VStack {
                Spacer()
                Rectangle()
                    .fill(Color.white.opacity(0.65))
                    .frame(height: 50 * scale)
            }
        }
    }
}

private struct PassportPortraitPlaceholder: View {
    let scale: CGFloat
    let color: Color

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 4 * scale)
                .fill(color.opacity(0.08))
            VStack(spacing: 4 * scale) {
                Circle()
                    .fill(color.opacity(0.16))
                    .frame(width: 36 * scale, height: 36 * scale)
                UnevenRoundedRectangle(topLeadingRadius: 30 * scale, topTrailingRadius: 30 * scale)
                    .fill(color.opacity(0.16))
                    .frame(width: 66 * scale, height: 36 * scale)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4 * scale))
        .overlay(
            RoundedRectangle(cornerRadius: 4 * scale)
                .strokeBorder(color.opacity(0.18), lineWidth: 1 * scale)
        )
    }
}

private struct PassportLabeledValue: View {
    let label: String
    let value: String
    let scale: CGFloat
    let color: Color
    var isNumber = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1 * scale) {
            Text(label)
                .font(.system(size: 6.5 * scale, weight: .semibold))
                .foregroundStyle(color.opacity(0.55))
                .lineLimit(1)
            Text(verbatim: value)
                .font(isNumber
                    ? .system(size: 10 * scale, weight: .semibold, design: .monospaced)
                    : .system(size: 10 * scale, weight: .semibold))
                .foregroundStyle(color.opacity(0.94))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

#if DEBUG
#Preview("Passport photo page") {
    PassportPhotoPageView(template: .examplePassport)
        .aspectRatio(PassportPhotoPageView.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding()
        .background(Color(uiColor: .systemGroupedBackground))
}
#endif
