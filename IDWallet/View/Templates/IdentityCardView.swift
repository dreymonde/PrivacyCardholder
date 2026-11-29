//
//  IdentityCardView.swift
//  IDWallet
//
//  Created by Oleg on 5/4/26.
//

import SwiftUI

struct IdentityCardView: View {
    let template: WalletIdentityCardTemplate

    private var inkColor: Color {
        template.textColor.color
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / 220

            ZStack(alignment: .topLeading) {
                IdentityCardBackground(template: template, scale: scale, reversed: false)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 10 * scale) {
                        HStack(alignment: .top, spacing: 5 * scale) {
                            Text((template.issuingCountry?.documentCode ?? "") + (template.issuingCountry?.emojiFlag ?? ""))
                                .font(.system(size: 28 * scale, weight: .heavy, design: .monospaced))
                                .foregroundStyle(inkColor.opacity(0.9))

                            Text((template.documentType ?? "").uppercased())
                                .font(.system(size: 9 * scale, weight: .bold))
                                .foregroundStyle(inkColor.opacity(0.75))
                                .offset(y: 7)
                        }

                        Spacer()

                        Text((template.documentNumber ?? "").uppercased())
                            .font(.system(size: 16 * scale, weight: .semibold, design: .monospaced))
                            .foregroundStyle(inkColor.opacity(0.95))
                    }
                    .padding(.top, 8 * scale)
                    .padding(.horizontal, 18 * scale)
                    .padding(.bottom, 8 * scale)

                    VStack {
                        HStack(alignment: .top, spacing: 15 * scale) {
                            IdentityPortraitPlaceholder(scale: scale, color: inkColor)
                                .aspectRatio(35/45, contentMode: .fit)
                                .frame(height: 130 * scale)
                                .padding(.top, 12 * scale)
                            
                            VStack(alignment: .leading, spacing: 7 * scale) {
                                IdentityLabeledValue(label: "Name", value: (template.fullName ?? ""), scale: scale * 1.2, color: inkColor)
                                HStack(alignment: .top, spacing: 7 * scale) {
                                    VStack(alignment: .leading, spacing: 7 * scale) {
                                        HStack(alignment: .top, spacing: 18 * scale) {
                                            IdentityLabeledValue(label: "Sex", value: (template.sex ?? "").uppercased(), scale: scale, color: inkColor)
                                            IdentityLabeledValue(label: "Nationality", value: (template.nationality?.documentCode ?? ""), scale: scale, color: inkColor)
                                        }
                                        if let category = template.documentCategory {
                                            IdentityLabeledValue(label: "Category", value: category.uppercased(), scale: scale, color: inkColor)
                                        }
                                    }
                                    Spacer()
                                    VStack(alignment: .leading, spacing: 7 * scale) {
                                        IdentityLabeledValue(label: "Date of birth", value: (template.dateOfBirth?.formatted() ?? ""), scale: scale, color: inkColor)
                                        IdentityLabeledValue(label: "Date of expiry", value: (template.dateOfExpiry?.formatted() ?? ""), scale: scale, color: inkColor)
                                    }
                                }
                            }
                            .padding(.top, 12 * scale)
                        }
                    }
                    .padding(.horizontal, 16 * scale)
                    .padding(.bottom, 14 * scale)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\((template.documentType ?? "")) \((template.documentNumber ?? "")), \((template.fullName ?? ""))")
        .background(.white)
    }
}

struct IdentityCardBackView: View {
    let template: WalletIdentityCardTemplate

    private var inkColor: Color {
        template.textColor.color
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / 220

            ZStack(alignment: .topLeading) {
                IdentityCardBackground(template: template, scale: scale, reversed: true)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 18 * scale) {
                        IdentityLabeledValue(label: "Date of issue", value: (template.dateOfIssue?.formatted() ?? ""), scale: scale, color: inkColor)
                        IdentityLabeledValue(label: "Issuing country", value: (template.issuingCountry?.documentCode ?? ""), scale: scale, color: inkColor)
                        IdentityLabeledValue(label: "Document type", value: (template.documentType ?? "").uppercased(), scale: scale, color: inkColor)

                        Spacer()
                    }
                    .padding(.top, 16 * scale)
                    .padding(.horizontal, 18 * scale)

                    HStack(alignment: .bottom) {
                        IdentityChip(scale: scale)
                            .frame(width: 47 * scale, height: 38 * scale)

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4 * scale) {
                            Text("Document number")
                                .font(.system(size: 7 * scale, weight: .bold))
                                .foregroundStyle(inkColor.opacity(0.58))
                            Text((template.documentNumber ?? "").uppercased())
                                .font(.system(size: 12 * scale, weight: .semibold, design: .monospaced))
                                .foregroundStyle(inkColor.opacity(0.92))
                        }
                    }
                    .padding(.horizontal, 28 * scale)
                    .padding(.top, 36 * scale)

                    Spacer()

                    VStack(alignment: .leading, spacing: 4 * scale) {
                        ForEach(machineReadableLines, id: \.self) { line in
                            Text(verbatim: line)
                                .font(.system(size: 12 * scale, weight: .medium, design: .monospaced))
                                .foregroundStyle(inkColor.opacity(0.6))
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 18 * scale)
                    .padding(.vertical, 8 * scale)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.6))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\((template.documentType ?? "")) \((template.documentNumber ?? "")) back, issued \((template.dateOfIssue?.formatted() ?? ""))")
        .background(.white)
    }

    private var machineReadableLines: [String] {
        let country = (template.issuingCountry?.documentCode ?? "").padding(toLength: 3, withPad: "<", startingAt: 0)
        let number = mrz((template.documentNumber ?? ""), length: 14)
        let birth = mrzDate(template.dateOfBirth)
        let expiry = mrzDate(template.dateOfExpiry)
        let nationality = (template.nationality?.documentCode ?? "").padding(toLength: 3, withPad: "<", startingAt: 0)
        let sex = (template.sex ?? "").uppercased().prefix(1)
        let name = mrz(
            ((template.fullName ?? "") + "   EXAMPLE DATA").replacingOccurrences(of: " ", with: "<<"),
            length: 36
        )

        let lines = [
            "ID\(country)\(number)",
            "\(birth)\(sex)\(expiry)\(nationality)<<<<<<<",
            name
        ]

        let maxLength = lines.map(\.count).max() ?? 0
        return lines.map { line in
            line + String(repeating: "<", count: maxLength - line.count)
        }
    }

    private func mrz(_ value: some StringProtocol, length: Int) -> String {
        String(value)
            .uppercased()
            .map { $0.isLetter || $0.isNumber ? String($0) : "<" }
            .joined()
            .padding(toLength: length, withPad: "<", startingAt: 0)
    }

    private func mrzDate(_ day: Day?) -> String {
        guard let day else {
            return "<<<<<<"
        }
        let digits = day.string.filter(\.isNumber)
        guard digits.count == 8 else {
            return mrz(day.string, length: 6)
        }

        let dayEnd = digits.index(digits.startIndex, offsetBy: 2)
        let monthEnd = digits.index(dayEnd, offsetBy: 2)
        let dayValue = digits[..<dayEnd]
        let monthValue = digits[dayEnd..<monthEnd]
        let yearValue = digits[monthEnd...].suffix(2)

        return "\(yearValue)\(monthValue)\(dayValue)"
    }
}

private struct IdentityCardBackground: View {
    let template: WalletIdentityCardTemplate
    let scale: CGFloat
    let reversed: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: reversed
                    ? [template.secondaryColor.color.opacity(0.52), Color.white.opacity(0.92), template.primaryColor.color.opacity(0.28)]
                    : [template.primaryColor.color.opacity(0.42), Color.white.opacity(0.90), template.secondaryColor.color.opacity(0.48)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            IdentitySecurityPattern(color: template.primaryColor.color, scale: scale)
                .opacity(0.25)

            IdentitySecurityPattern(color: template.secondaryColor.color, scale: scale)
                .rotationEffect(.degrees(180))
                .opacity(0.18)

            HStack {
                Text((template.issuingCountry?.documentCode ?? ""))
                    .font(.system(size: 72 * scale, weight: .black, design: .rounded))
                    .foregroundStyle(template.primaryColor.color.opacity(0.10))
                Spacer()
            }
            .padding(.leading, 26 * scale)
            .padding(.bottom, 10 * scale)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

private struct IdentitySecurityPattern: View {
    let color: Color
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let step = 12 * scale
            guard step > 0 else {
                return
            }

            var path = Path()
            stride(from: -size.height, through: size.width, by: step).forEach { offset in
                path.move(to: CGPoint(x: offset, y: 0))
                path.addCurve(
                    to: CGPoint(x: offset + size.height, y: size.height),
                    control1: CGPoint(x: offset + size.width * 0.20, y: size.height * 0.22),
                    control2: CGPoint(x: offset + size.width * 0.72, y: size.height * 0.78)
                )
            }

            context.stroke(path, with: .color(color), lineWidth: 0.6 * scale)
        }
    }
}

private struct IdentityPortraitPlaceholder: View {
    let scale: CGFloat
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7 * scale)
                .fill(Color.white.opacity(0.34))
                .overlay(
                    RoundedRectangle(cornerRadius: 7 * scale)
                        .strokeBorder(color.opacity(0.16), lineWidth: 1 * scale)
                )

            VStack(spacing: 4 * scale) {
                ForEach(0..<7, id: \.self) { index in
                    Capsule()
                        .fill(color.opacity(index.isMultiple(of: 2) ? 0.16 : 0.08))
                        .frame(width: CGFloat(28 + index * 4) * scale, height: 2 * scale)
                }
            }
        }
    }
}

private struct IdentityLabeledValue: View {
    let label: String
    let value: String
    let scale: CGFloat
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 1 * scale) {
            Text(label)
                .font(.system(size: 7 * scale, weight: .bold))
                .foregroundStyle(color.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.55)

            Text(value)
                .font(.system(size: 11 * scale, weight: .semibold))
                .foregroundStyle(color.opacity(0.94))
                .lineLimit(2)
                .minimumScaleFactor(0.65)
        }
    }
}

private struct IdentityChip: View {
    let scale: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7 * scale)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.74, green: 0.55, blue: 0.22),
                            Color(red: 0.96, green: 0.82, blue: 0.38),
                            Color(red: 0.56, green: 0.40, blue: 0.14)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7 * scale)
                        .strokeBorder(Color.black.opacity(0.28), lineWidth: 1 * scale)
                )

            VStack(spacing: 6 * scale) {
                Rectangle().fill(Color.black.opacity(0.35)).frame(height: 1 * scale)
                Rectangle().fill(Color.black.opacity(0.35)).frame(height: 1 * scale)
            }
            .padding(.horizontal, 6 * scale)

            HStack(spacing: 8 * scale) {
                Rectangle().fill(Color.black.opacity(0.35)).frame(width: 1 * scale)
                Rectangle().fill(Color.black.opacity(0.35)).frame(width: 1 * scale)
            }
            .padding(.vertical, 5 * scale)
        }
    }
}

private let _previewIdentityTemplate = WalletIdentityCardTemplate(
    issuingCountry: .region(Locale.Region("SK")),
    documentType: "Identity Card",
    documentCategory: "Temporary",
    documentNumber: "ID0114457",
    fullName: "ALEX MORGAN",
    sex: "F",
    nationality: .region(Locale.Region("US")),
    dateOfBirth: Day(string: "08-08-1988"),
    dateOfIssue: Day(string: "20-08-2020"),
    dateOfExpiry: Day(string: "30-06-2025"),
    additionalCopyableFields: ["Hidden": "Value"],
    additionalNonCopyableFields: ["Hidden": "Value"],
    primaryColor: .init(universal: .init(hex: 0x496ACB)),
    secondaryColor: .init(universal: .init(hex: 0xE48AA8)),
    textColor: .init(universal: .init(hex: 0x27324B))
)

#Preview("Identity Front") {
    IdentityCardView(template: _previewIdentityTemplate)
        .aspectRatio(1.568, contentMode: .fit)
        .cornerRadius(16)
        .padding()
        .background(Color(uiColor: .systemGroupedBackground))
}

#Preview("Identity Back") {
    IdentityCardBackView(template: _previewIdentityTemplate)
        .aspectRatio(1.568, contentMode: .fit)
        .cornerRadius(16)
        .padding()
        .background(Color(uiColor: .systemGroupedBackground))
}
