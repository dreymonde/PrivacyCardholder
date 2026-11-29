//
//  SnapshotTests.swift
//  IDWalletSnapshotTests
//

import SnapshotTesting
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import IDWallet

/// Pictures of screens and views in the states that matter, in light and dark, committed to the
/// repo. Each flow's suite lives in its own file, so its images land in a folder of their own:
/// `__Snapshots__/<file name>/<test>.<light|dark>.png`.
///
/// **These record; they do not compare.** Every run rewrites any image that changed, and nothing
/// here fails on a layout change. The images are the output and `git diff` reviews them: a changed
/// PNG shows up in `git status`, gets looked at, and is kept or reverted like any other change.
///
/// Images depend on the simulator device and OS version, so run these only on an iPhone 17 Pro
/// simulator with iOS 26.5; anywhere else rewrites every PNG for no reason.
///
/// The flows' suites are nested here so that `.serialized` covers all of them: they share the key
/// window, and a suite waiting on background work must not let another one render meanwhile.
@Suite("Snapshots", .serialized)
struct SnapshotTests {
    /// The appearance the value being recorded is made for.
    @TaskLocal static var appearance = UIUserInterfaceStyle.light

    /// Shows a view controller in a window of its own, in the appearance being recorded, while
    /// `body` runs, then takes it out again. For screens that only do their work on screen, such as
    /// the camera, or that SwiftUI only builds in a window.
    @MainActor
    static func shown<ViewController: UIViewController, Result>(
        _ viewController: ViewController,
        _ body: (ViewController, UIWindow) async throws -> Result
    ) async throws -> Result {
        viewController.overrideUserInterfaceStyle = appearance
        return try await TestSupport.shown(viewController, body)
    }

    /// Opens a menu button's menu at the button, as a tap does, and waits for the menu to settle.
    ///
    /// UIKit has no public call that presents a button's menu. This uses the context menu
    /// interaction's private `_presentMenuAtLocation:`, in tests only. The menu is drawn inside the
    /// window it is presented from, so `recordWindowSnapshot` captures it.
    ///
    /// The menu is presented without animation: its appearance animation would otherwise hold the
    /// wait for about 1.4 seconds per image.
    @MainActor
    static func presentMenu(of button: UIButton, in window: UIWindow) async throws {
        let interaction = try #require(
            button.interactions.compactMap { $0 as? UIContextMenuInteraction }.first,
            "The button has no menu"
        )
        let selector = NSSelectorFromString("_presentMenuAtLocation:")
        try #require(interaction.responds(to: selector), "UIKit no longer presents menus through this selector")
        typealias PresentMenu = @convention(c) (AnyObject, Selector, CGPoint) -> Void
        let presentMenu = unsafeBitCast(interaction.method(for: selector), to: PresentMenu.self)
        UIView.performWithoutAnimation {
            presentMenu(interaction, selector, CGPoint(x: button.bounds.midX, y: button.bounds.midY))
        }
        var previousFrame: Data?
        try await TestSupport.waitUntil(
            {
                guard window.subviews.contains(where: { String(describing: type(of: $0)).contains("ContextMenuContainer") }),
                      !window.hasRunningAnimations
                else {
                    return false
                }
                // The menu's glass keeps settling after its animations end, so wait for two frames alike.
                let frame = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }.pngData()
                defer { previousFrame = frame }
                return frame != nil && frame == previousFrame
            },
            "The menu was not presented"
        )
    }

    /// Waits until the alert `viewController` presents is in place.
    @MainActor
    static func waitForAlert(over viewController: UIViewController) async throws {
        try await TestSupport.waitUntil(
            {
                guard let alert = viewController.presentedViewController as? UIAlertController else {
                    return false
                }
                return alert.viewIfLoaded?.window != nil && !alert.isBeingPresented
            },
            "The alert was not presented"
        )
    }

    // MARK: Sample data

    static let identityRecognizedTexts: [RecognizedCardText] = [
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000010")!, side: .front, text: "SVKU", boundingBox: CGRect(x: 0.05140187028816197, y: 0.06666666648148145, width: 0.20327102803738317, height: 0.10000000000000009)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000011")!, side: .front, text: "IDENTITY CARD", boundingBox: CGRect(x: 0.29672896948014027, y: 0.059259259444444434, width: 0.1985981308411215, height: 0.03703703703703709)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000012")!, side: .front, text: "Name", boundingBox: CGRect(x: 0.37818483485018006, y: 0.28736260344636455, width: 0.06839668416531286, height: 0.04008960723876953)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000013")!, side: .front, text: "ALEX MORGAN", boundingBox: CGRect(x: 0.3750000049054718, y: 0.34210526273599673, width: 0.2708333273914373, height: 0.059746588601006345)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000014")!, side: .front, text: "Sex", boundingBox: CGRect(x: 0.37850467257009346, y: 0.44444444418518514, width: 0.03738317757009346, height: 0.025925925925925908)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000015")!, side: .front, text: "F", boundingBox: CGRect(x: 0.37616822408878503, y: 0.4925925928148147, width: 0.021028037383177545, height: 0.03703703703703709)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000016")!, side: .front, text: "Nationality", boundingBox: CGRect(x: 0.46487796682744026, y: 0.44018364091770523, width: 0.1076272447532583, height: 0.03815123593365699)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000017")!, side: .front, text: "USA", boundingBox: CGRect(x: 0.46728971998961577, y: 0.4888888887242798, width: 0.06542056074766356, height: 0.0444444444444444)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000018")!, side: .front, text: "Category", boundingBox: CGRect(x: 0.3804544670856304, y: 0.5777832643143732, width: 0.08734008753411127, height: 0.03032481228863748)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000019")!, side: .front, text: "TEMPORARY", boundingBox: CGRect(x: 0.37616822537642775, y: 0.6259259257201646, width: 0.19392523364485986, height: 0.0444444444444444)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000020")!, side: .front, text: "ID0114457", boundingBox: CGRect(x: 0.6939252349182242, y: 0.051851851648148095, width: 0.25467289719626174, height: 0.062962962962963)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000021")!, side: .front, text: "Date of birth", boundingBox: CGRect(x: 0.7733644869937694, y: 0.44074074058641977, width: 0.12149532710280375, height: 0.033333333333333326)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000022")!, side: .front, text: "08/08/1988", boundingBox: CGRect(x: 0.7733644849948079, y: 0.48888888903292194, width: 0.17757009345794383, height: 0.04814814814814816)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000023")!, side: .front, text: "Date of expiry", boundingBox: CGRect(x: 0.7732677610338182, y: 0.5768666971740717, width: 0.13570747197231403, height: 0.03885919782850478)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000024")!, side: .front, text: "06/30/2030", boundingBox: CGRect(x: 0.7732438427351197, y: 0.624838357242561, width: 0.18248427916910048, height: 0.05402698870058409)),
    ]

    /// The front of the identity card in `identityTemplate`, as a photo cut out to the card: at
    /// scale 1, like a photo.
    @MainActor
    static let identityCardPhoto: UIImage = {
        let renderer = ImageRenderer(content: IdentityCardView(template: TestSupport.identityTemplate).frame(width: 856, height: 540))
        renderer.scale = 1
        return renderer.uiImage ?? UIImage()
    }()

    // MARK: Other cards

    /// A sample document the app has no type for, as a photo cut out to it, with the text on it as
    /// recognized text.
    struct SampleOtherDocument {
        let image: UIImage
        let recognizedTexts: [RecognizedCardText]

        /// - Parameters:
        ///   - size: In pixels: the photo is at scale 1, like a photo.
        ///   - lines: From the top, each with its font size as a fraction of the width.
        init(size: CGSize, band: UIColor, heading: String, lines: [(text: String, fontSize: CGFloat, weight: UIFont.Weight)], firstTextID: Int) {
            var boxes: [(String, CGRect)] = []
            let margin = size.width * 0.07
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor(red: 0.97, green: 0.96, blue: 0.93, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                let bandHeight = size.width * 0.16
                band.setFill()
                context.fill(CGRect(x: 0, y: 0, width: size.width, height: bandHeight))

                func draw(_ text: String, at origin: CGPoint, font: UIFont, color: UIColor) -> CGFloat {
                    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                    let textSize = (text as NSString).size(withAttributes: attributes)
                    (text as NSString).draw(at: origin, withAttributes: attributes)
                    boxes.append((text, CGRect(origin: origin, size: textSize)))
                    return textSize.height
                }
                let headingFont = UIFont.systemFont(ofSize: size.width * 0.06, weight: .bold)
                _ = draw(heading, at: CGPoint(x: margin, y: (bandHeight - headingFont.lineHeight) / 2), font: headingFont, color: .white)
                var y = bandHeight + size.width * 0.07
                for line in lines {
                    let font = UIFont.systemFont(ofSize: size.width * line.fontSize, weight: line.weight)
                    y += draw(line.text, at: CGPoint(x: margin, y: y), font: font, color: UIColor(red: 0.13, green: 0.15, blue: 0.17, alpha: 1)) + size.width * 0.035
                }
            }
            recognizedTexts = boxes.enumerated().map { index, box in
                RecognizedCardText(
                    id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", firstTextID + index))!,
                    side: .front,
                    text: box.0,
                    boundingBox: box.1.applying(CGAffineTransform(scaleX: 1 / size.width, y: 1 / size.height))
                )
            }
        }
    }

    /// A health insurance card, the size of a payment card.
    static let insuranceCardDocument = SampleOtherDocument(
        size: CGSize(width: 856, height: 540),
        band: UIColor(red: 0.12, green: 0.42, blue: 0.47, alpha: 1),
        heading: "CITY HEALTH",
        lines: [("Health insurance card", 0.045, .regular), ("80 4210 5566", 0.07, .semibold), ("ALEX MORGAN", 0.05, .medium)],
        firstTextID: 200
    )

    /// A certificate on a sheet of A-series paper, standing.
    static let certificateDocument = SampleOtherDocument(
        size: CGSize(width: 1000, height: 1414),
        band: UIColor(red: 0.38, green: 0.30, blue: 0.52, alpha: 1),
        heading: "VACCINATION CERTIFICATE",
        lines: [("ALEX MORGAN", 0.06, .semibold), ("No. VC-2041-7783", 0.05, .medium), ("Issued 05.03.2021", 0.04, .regular), ("City Clinic, Bratislava", 0.04, .regular)],
        firstTextID: 220
    )

    /// The certificate lying on a desk, as a photo from the camera or the library would show it.
    static let certificatePhoto: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1600), format: format).image { context in
            UIColor(red: 0.42, green: 0.36, blue: 0.30, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1600))
            certificateDocument.image.draw(in: certificateInPhoto)
        }
    }()

    static let certificateInPhoto = CGRect(x: 150, y: 160, width: 900, height: 900 * 1.414)

    /// An other card added as card-shaped, with a title, a number and a field of each kind.
    static let insuranceCard = TestSupport.walletCard(
        id: "insurance",
        title: "Health insurance",
        cardType: .other,
        frontImage: insuranceCardDocument.image,
        template: .otherCard(WalletOtherCardTemplate(
            title: "Health insurance",
            number: "80 4210 5566",
            additionalCopyableFields: ["Name": "ALEX MORGAN"],
            additionalNonCopyableFields: ["Insurer": "City Health"]
        ))
    )

    /// An other card added as any shape: its photo keeps the sheet's proportions.
    static let certificateCard = TestSupport.walletCard(
        id: "certificate",
        title: "Vaccination certificate",
        cardType: .other,
        frontImage: certificateDocument.image,
        template: .otherCard(WalletOtherCardTemplate(title: "Vaccination certificate", number: "VC-2041-7783", shape: .anyShape))
    )

    static func scannedSide(_ image: UIImage) -> ScannedCardSide {
        ScannedCardSide(
            document: ScannedDocument(
                image: image,
                originalImage: TestSupport.cardPhoto,
                quad: Quadrilateral(
                    topLeft: CGPoint(x: TestSupport.cardInPhoto.minX, y: TestSupport.cardInPhoto.minY),
                    topRight: CGPoint(x: TestSupport.cardInPhoto.maxX, y: TestSupport.cardInPhoto.minY),
                    bottomRight: CGPoint(x: TestSupport.cardInPhoto.maxX, y: TestSupport.cardInPhoto.maxY),
                    bottomLeft: CGPoint(x: TestSupport.cardInPhoto.minX, y: TestSupport.cardInPhoto.maxY)
                ),
                usesCardProportions: true
            ),
            source: .camera
        )
    }

    /// An Israeli passport, in the blues of Israel's.
    static let passportTemplate = WalletPassportTemplate(
        passportNumber: "35418972",
        surname: "LEVI",
        givenNames: "DANA",
        dateOfBirth: Day(string: "08-08-1988"),
        dateOfIssue: Day(string: "20-08-2020"),
        dateOfExpiry: Day(string: "19-08-2030"),
        authority: "Population and Immigration Authority",
        issuingCountry: .region(Locale.Region("IL")),
        nationality: .region(Locale.Region("IL")),
        sex: "F",
        placeOfBirth: "Jerusalem",
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:],
        primaryColor: HEXColorAsset(universal: HEXColor(hex: 0x0038B8)),
        secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0x7FA7D9)),
        textColor: HEXColorAsset(universal: HEXColor(hex: 0x14284B))
    )

    /// A two-page PDF, the card's front on the first page and its back on the second, each the size
    /// of a real card on an A4 sheet.
    static func twoPageFile() async throws -> ScanFilePages {
        let card = CGSize(width: 243, height: 153)
        return try await pdfFile(pages: [(TestSupport.cardFront, card), (TestSupport.cardBack, card)])
    }

    /// A PDF of A4 sheets, one image to a sheet at its size in points, centred across the sheet,
    /// with every page's thumbnail drawn so the page picker shows them as it appears.
    static func pdfFile(pages: [(image: UIImage, size: CGSize)]) async throws -> ScanFilePages {
        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let data = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in pages {
                context.beginPage()
                page.image.draw(in: CGRect(x: (sheet.width - page.size.width) / 2, y: 140, width: page.size.width, height: page.size.height))
            }
        }
        let file = try #require(ScanFilePages(data: data))
        for index in 0..<file.count {
            _ = await file.thumbnail(at: index)
        }
        return file
    }
}

// MARK: - Recording

/// Glass bar buttons render a channel or two differently from one run to the next. A change
/// that small is not a change, and must not rewrite the image.
private let perceptualPrecision: Float = 0.98

/// Records a fresh view controller per appearance, at iPhone 17 Pro size unless told otherwise.
/// `precision` is the share of pixels that must match for the image to count as unchanged.
@MainActor
func recordSnapshot(
    on configuration: ViewImageConfig = .iPhone17Pro,
    precision: Float = 1,
    _ makeViewController: () async throws -> UIViewController,
    fileID: StaticString = #fileID,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) async throws {
    try await recordSnapshot(
        makeViewController,
        applying: { viewController, style in viewController.overrideUserInterfaceStyle = style },
        as: .image(on: configuration, drawHierarchyInKeyWindow: true, precision: precision, perceptualPrecision: perceptualPrecision),
        fileID: fileID, file: file, testName: testName, line: line, column: column
    )
}

/// Records a fresh view per appearance, at the size of its frame, at the device's scale unless
/// told otherwise.
@MainActor
func recordSnapshot(
    displayScale: CGFloat? = nil,
    _ makeView: () -> UIView,
    fileID: StaticString = #fileID,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) async throws {
    var traits = ViewImageConfig.iPhone17Pro.traits
    if let displayScale {
        traits = traits.modifyingTraits { $0.displayScale = displayScale }
    }
    try await recordSnapshot(
        makeView,
        applying: { view, style in view.overrideUserInterfaceStyle = style },
        as: .image(drawHierarchyInKeyWindow: true, perceptualPrecision: perceptualPrecision, traits: traits),
        fileID: fileID, file: file, testName: testName, line: line, column: column
    )
}

/// Records the whole window a fresh view controller is shown in, once `interact` has run, at the
/// size of the screen. For what the app presents over a screen, such as
/// an action sheet: it is drawn in the window, outside the view controller's view.
///
/// `precision` is the share of pixels that must match for the image to count as unchanged.
@MainActor
func recordWindowSnapshot<ViewController: UIViewController>(
    precision: Float = 1,
    fileID: StaticString = #fileID,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column,
    _ makeViewController: () async throws -> ViewController,
    interact: (ViewController) async throws -> Void
) async throws {
    try await recordSnapshot(
        {
            try await SnapshotTests.shown(try await makeViewController()) { viewController, window in
                window.overrideUserInterfaceStyle = SnapshotTests.appearance
                try await interact(viewController)
                let capture = {
                    UIGraphicsImageRenderer(bounds: window.bounds, format: UIGraphicsImageRendererFormat(for: window.traitCollection)).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                }
                return SnapshotProfile.current?.measure("capture", capture) ?? capture()
            }
        },
        applying: { _, _ in },
        as: .image(precision: precision, perceptualPrecision: perceptualPrecision),
        fileID: fileID, file: file, testName: testName, line: line, column: column
    )
}

/// Writes the image if it is new or has changed, and never fails.
///
/// `verifySnapshot` is the call `assertSnapshot` makes, except that it returns the message
/// instead of raising it. In `.failed` mode that message only ever says an image was recorded,
/// which `git status` is about to say more usefully. `.failed` rather than `.all` leaves a
/// matching image untouched, so a run that changes nothing writes nothing.
///
/// A fresh value per appearance, rather than one value re-rendered with new traits, because
/// colors resolved to `CGColor` at setup keep the appearance they were set up in.
///
/// The appearance is set with `overrideUserInterfaceStyle` rather than the strategy's `traits`:
/// those reach the screen's content but left the navigation bar's buttons and title drawn white
/// in light mode. Drawing the hierarchy in the key window renders blurs and glass, which layer
/// rendering leaves out.
///
/// The value is made with `SnapshotTests.appearance` bound to the style, so a screen shown in a
/// window of its own before recording (`SnapshotTests.shown`) is set up in that style too.
@MainActor
private func recordSnapshot<Value>(
    _ makeValue: () async throws -> Value,
    applying applyStyle: (Value, UIUserInterfaceStyle) -> Void,
    as strategy: Snapshotting<Value, UIImage>,
    fileID: StaticString,
    file: StaticString,
    testName: String,
    line: UInt,
    column: UInt
) async throws {
    SnapshotArtifacts.redirect()
    for style in [UIUserInterfaceStyle.light, .dark] {
        let profile = SnapshotProfile.isEnabled ? SnapshotProfile(file: file, test: testName, appearance: style) : nil
        let value = try await SnapshotProfile.$current.withValue(profile) {
            try await SnapshotTests.$appearance.withValue(style) { try await makeValue() }
        }
        applyStyle(value, style)
        profile?.didPrepare()
        let comparedStrategy = strategy.comparingAsStored
        let strategy = profile?.instrument(comparedStrategy) ?? comparedStrategy
        let message = verifySnapshot(
            of: value,
            as: strategy,
            named: style == .dark ? "dark" : "light",
            record: .failed,
            fileID: fileID,
            file: file,
            testName: testName,
            line: line,
            column: column
        )
        try SnapshotArtifacts.removeAll()
        profile?.finish(recorded: message != nil)
    }
}

/// Where SnapshotTesting writes the image of a failed comparison. `.failed` records that image as
/// the reference anyway, so the copy is never needed. Its default, `tmp/<file name>`, would also
/// put the export screens' copies in `tmp/Export`, the folder of `CardExportFiles`.
private enum SnapshotArtifacts {
    static let directory = URL.temporaryDirectory.appending(path: "SnapshotArtifacts", directoryHint: .isDirectory)

    /// SnapshotTesting reads the variable on every comparison.
    static func redirect() {
        _ = environment
    }

    private static let environment: Void = {
        setenv("SNAPSHOT_ARTIFACTS", directory.path, 1)
    }()

    static func removeAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else {
            return
        }
        try FileManager.default.removeItem(at: directory)
    }
}


extension UIView {
    /// Leaves the view and its subviews in their final state, for an animation that never ends.
    func removeAnimations() {
        layer.removeAllAnimations()
        subviews.forEach { $0.removeAnimations() }
    }
}

extension ViewImageConfig {
    /// SnapshotTesting has no iPhone 17 Pro, so the traits are its iPhone 13 Pro's, except for the
    /// text size: those set `.medium`, one step below `.large`, the size an iPhone starts at.
    private static let iPhone17ProTraits = ViewImageConfig.iPhone13Pro.traits.modifyingTraits {
        $0.preferredContentSizeCategory = .large
    }

    static let iPhone17Pro = ViewImageConfig(
        safeArea: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0),
        size: TestSupport.screenSize,
        traits: iPhone17ProTraits
    )

    /// A sheet at its medium detent: half the screen, reaching its bottom edge.
    static let iPhone17ProMediumSheet = ViewImageConfig(
        safeArea: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 0),
        size: CGSize(width: 402, height: 874 / 2),
        traits: iPhone17ProTraits
    )

    /// The iPhone SE's screen, 375 points wide, and the same screen with Display Zoom, 320. The
    /// traits stay the iPhone 17 Pro's, so only the width and height change.
    static let iPhoneSE = ViewImageConfig(
        safeArea: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0),
        size: CGSize(width: 375, height: 667),
        traits: iPhone17ProTraits
    )

    static let iPhoneSEDisplayZoom = ViewImageConfig(
        safeArea: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0),
        size: CGSize(width: 320, height: 568),
        traits: iPhone17ProTraits
    )
}

extension SnapshotTests {
    /// The Israeli passport saved from a photo of its photo page, with a facing page, a cover and a
    /// visa after it.
    static let passportWithPagesCard = TestSupport.walletCard(
        id: "passport-pages",
        title: "Israel passport",
        cardType: .passport,
        frontImage: SimulatedScanCamera.drawPhotoPage(),
        template: .passport(passportTemplate)
    )

    /// The same passport with its photo page stored standing, turned a quarter clockwise, as a
    /// build before pages were always laid flat could store it.
    static let passportWithStandingPhotoPageCard: WalletCardWithImagesWithTemplate = {
        let photoPage = SimulatedScanCamera.drawPhotoPage()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let standing = UIGraphicsImageRenderer(size: CGSize(width: photoPage.size.height, height: photoPage.size.width), format: format).image { context in
            context.cgContext.translateBy(x: photoPage.size.height, y: 0)
            context.cgContext.rotate(by: .pi / 2)
            photoPage.draw(at: .zero)
        }
        return TestSupport.walletCard(
            id: passportWithPagesCard.card.id.rawValue,
            title: "Israel passport",
            cardType: .passport,
            frontImage: standing,
            template: .passport(passportTemplate)
        )
    }()

    /// The same passport stored with no extra pages.
    static let passportWithoutPagesCard = TestSupport.walletCard(
        id: "passport-no-pages",
        title: "Israel passport",
        cardType: .passport,
        frontImage: SimulatedScanCamera.drawPhotoPage(),
        template: .passport(passportTemplate)
    )

    static let passportPageSize = CGSize(width: 1250, height: 880)

    /// Pages drawn at scale 1, like photos.
    private static func drawPage(size: CGSize, background: UIColor, title: String, titleColor: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            background.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 64, weight: .bold), .foregroundColor: titleColor]
            (title as NSString).draw(at: CGPoint(x: 70, y: 70), withAttributes: attributes)
            titleColor.withAlphaComponent(0.3).setFill()
            for row in 0..<5 {
                context.fill(CGRect(x: 70, y: 220 + CGFloat(row) * 110, width: size.width - 140, height: 3))
            }
        }
    }

    static let passportExtraPages: [(kind: WalletCardExtraPageKind, name: String?, image: UIImage)] = [
        (.facingPage, nil, drawPage(size: passportPageSize, background: UIColor(red: 0.95, green: 0.95, blue: 0.92, alpha: 1), title: "OBSERVATIONS", titleColor: UIColor(red: 0.30, green: 0.38, blue: 0.52, alpha: 1))),
        (.cover, nil, drawPage(size: CGSize(width: passportPageSize.height, height: passportPageSize.width), background: UIColor(red: 0.10, green: 0.17, blue: 0.33, alpha: 1), title: "PASSPORT", titleColor: UIColor(red: 0.84, green: 0.73, blue: 0.47, alpha: 1))),
        (.visa, "Work visa", drawPage(size: CGSize(width: passportPageSize.height, height: passportPageSize.width), background: UIColor(red: 0.96, green: 0.90, blue: 0.93, alpha: 1), title: "VISA", titleColor: UIColor(red: 0.42, green: 0.21, blue: 0.31, alpha: 1))),
    ]

    /// The passport and its extra pages, stored as Save stores them.
    static func seedPassportWithPages(in database: any DatabaseWriter, card: WalletCardWithImagesWithTemplate = passportWithPagesCard) throws {
        try TestSupport.seed([card], in: database)
        try database.write { db in
            try db.seed {
                for (index, page) in passportExtraPages.enumerated() {
                    WalletCardExtraPage(
                        id: WalletCardExtraPageID(rawValue: "passport-page-\(index)"),
                        cardID: passportWithPagesCard.card.id,
                        sortOrder: index,
                        kind: page.kind,
                        name: page.name,
                        full: .jpeg(page.image)
                    )
                }
            }
        }
    }
}

extension Snapshotting where Format == UIImage {
    /// The render is in extended sRGB, and a reference read back from its PNG is in Display P3.
    /// SnapshotTesting first compares their bytes, which any change fails, however small. Its
    /// perceptual comparison then reads both without converting colours, so even an unchanged
    /// picture is more than ΔE 2 off wherever its colours are saturated: a change of a few
    /// pixels, far below the threshold, failed the whole image. A failed comparison is tried again
    /// with the render put through the PNG encoding the reference went through.
    fileprivate var comparingAsStored: Self {
        var snapshotting = self
        let diff = diffing.diffV2
        snapshotting.diffing.diffV2 = { reference, new in
            guard let failure = diff(reference, new) else {
                return nil
            }
            guard let data = new.pngData(), let stored = UIImage(data: data, scale: new.scale) else {
                return failure
            }
            return diff(reference, stored)
        }
        return snapshotting
    }
}
