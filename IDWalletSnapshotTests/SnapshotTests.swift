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

    /// The text Vision reads on `TestSupport.identityCardPhoto`.
    static let identityRecognizedTexts: [RecognizedCardText] = [
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000010")!, side: .front, text: "SVK", boundingBox: CGRect(x: 0.05325443854688209, y: 0.04215456660061245, width: 0.1760355029585799, height: 0.10304449648711955)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000011")!, side: .front, text: "POBYTOVÁ KARTA", boundingBox: CGRect(x: 0.32692307710798824, y: 0.04918032756147539, width: 0.2988165680473373, height: 0.049180327868852514)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000012")!, side: .front, text: "RESIDENCE CARD", boundingBox: CGRect(x: 0.3284023642603551, y: 0.11241217807962534, width: 0.2603550295857988, height: 0.02810304449648704)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000013")!, side: .front, text: "TVWN", boundingBox: CGRect(x: 0.3609467459812623, y: 0.17798594843871973, width: 0.025147928994082802, height: 0.011709601873536313)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000014")!, side: .front, text: "MENO / NAME", boundingBox: CGRect(x: 0.3372781075591716, y: 0.22248243545667445, width: 0.10502958579881655, height: 0.023419203747072626)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000015")!, side: .front, text: "ALEX MORGAN", boundingBox: CGRect(x: 0.3357988151462854, y: 0.255269320973198, width: 0.25591715976331364, height: 0.04683840749414525)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000016")!, side: .front, text: "POHLAVIE / SEX", boundingBox: CGRect(x: 0.337278107285503, y: 0.3372365338407495, width: 0.12426035502958577, height: 0.023419203747072626)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000017")!, side: .front, text: "ŠTÁTNA PRÍSLUŠNOSŤ / NATIONALITY", boundingBox: CGRect(x: 0.511834320247781, y: 0.33255269358899286, width: 0.2943786982248521, height: 0.030444964871194413)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000018")!, side: .front, text: "F", boundingBox: CGRect(x: 0.338757396348003, y: 0.37002341899882907, width: 0.019230769230769218, height: 0.032786885245901676)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000019")!, side: .front, text: "USA", boundingBox: CGRect(x: 0.5118343198317308, y: 0.3723653398126463, width: 0.05769230769230771, height: 0.0374707259953162)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000020")!, side: .front, text: "DÁTUM NARODENIA / DATE OF BIRTH", boundingBox: CGRect(x: 0.337278104127219, y: 0.4355971893911007, width: 0.2618343195266272, height: 0.030444964871194413)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000021")!, side: .front, text: "14.07.1990", boundingBox: CGRect(x: 0.3372781050443787, y: 0.47306791576112417, width: 0.1464497041420118, height: 0.03981264637002335)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000022")!, side: .front, text: "PLATNOST DO / CARD EXPIRY", boundingBox: CGRect(x: 0.6272189376109468, y: 0.44028103026932086, width: 0.21597633136094674, height: 0.02810304449648704)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000023")!, side: .front, text: "22.11.2031", boundingBox: CGRect(x: 0.6272189350591716, y: 0.47540983648711943, width: 0.14201183431952658, height: 0.042154566744730726)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000024")!, side: .front, text: "DRUH POBYTU / TYPE OF PERMIT", boundingBox: CGRect(x: 0.337278104275148, y: 0.5433255266744731, width: 0.24704142011834324, height: 0.025761124121779888)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000025")!, side: .front, text: "PRECHODNY POBYT", boundingBox: CGRect(x: 0.33875739808616867, y: 0.5807962528249415, width: 0.26183431952662717, height: 0.03512880562060883)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000026")!, side: .front, text: "POZNÁMKY / REMARKS", boundingBox: CGRect(x: 0.336953452682387, y: 0.6561449811436895, width: 0.18399374019464793, height: 0.03565699825242197)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000027")!, side: .front, text: "ZAMESTNANIE", boundingBox: CGRect(x: 0.33727810752794213, y: 0.6955503511839708, width: 0.1834319526627219, height: 0.032786885245901676)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000028")!, side: .front, text: "РK9034571", boundingBox: CGRect(x: 0.7396449713325938, y: 0.05386416850117093, width: 0.2204142011834319, height: 0.051522248243559776)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000029")!, side: .front, text: "SPECIMEN", boundingBox: CGRect(x: 0.7834820195274181, y: 0.21297233774713487, width: 0.22684837657319012, height: 0.4719666742329296)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000030")!, side: .front, text: "ČÍSLO DOKLADU / DOCUMENT NO.", boundingBox: CGRect(x: 0.04437869509985218, y: 0.8641686179156909, width: 0.25591715976331364, height: 0.02810304449648704)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000031")!, side: .front, text: "US78456293", boundingBox: CGRect(x: 0.045857989023668604, y: 0.9039812645081967, width: 0.17159763313609466, height: 0.03512880562060894)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000032")!, side: .front, text: "VYDÁVA / ISSUING AUTHORITY", boundingBox: CGRect(x: 0.35355029784270214, y: 0.8641686181303668, width: 0.23816568047337278, height: 0.025761124121779888)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000033")!, side: .front, text: "MV SR - OCP", boundingBox: CGRect(x: 0.35650887693364325, y: 0.9063231848778855, width: 0.16715976331360943, height: 0.032786885245901676)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000034")!, side: .front, text: "DATUM VYDANIA / DATE OF ISSUE", boundingBox: CGRect(x: 0.6523668618713018, y: 0.8618266980288837, width: 0.24408284023668636, height: 0.025761124121779888)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000035")!, side: .front, text: "23.11.2026", boundingBox: CGRect(x: 0.6508875740877712, y: 0.9016393445940671, width: 0.13905325443786987, height: 0.03981264637002335)),
    ]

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

    /// A specimen health insurance card wider than a payment card, as a photo cut out to the card,
    /// at scale 1, with the text Vision read on it once on macOS (`.accurate`, no language
    /// correction), in its order and spelling.
    static let insuranceCardDocument = SampleDocument(
        photo: ScanFixtures.photo("ezra-health-card"),
        recognizedTexts: [
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000400")!, side: .front, text: ",EZRA HEALTHCARE", boundingBox: CGRect(x: 0.135174414929233, y: 0.11609498682916097, width: 0.5014534984845571, height: 0.0738786271039178)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000401")!, side: .front, text: "RxBIN: 610011", boundingBox: CGRect(x: 0.03924418752176938, y: 0.2902374682583754, width: 0.22674418236925192, height: 0.042703709321863514)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000402")!, side: .front, text: "RxPCN: EZRX", boundingBox: CGRect(x: 0.037790699575693115, y: 0.3482352941101793, width: 0.20058138753466037, height: 0.04235294117647059)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000403")!, side: .front, text: "RxGrp:EZHCOMM", boundingBox: CGRect(x: 0.03633720606563398, y: 0.401055409080455, width: 0.28197674924227856, height: 0.05540897144990797)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000404")!, side: .front, text: "ID:", boundingBox: CGRect(x: 0.03197674472608976, y: 0.5540897110075479, width: 0.049418602582704224, height: 0.039577834185431926)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000405")!, side: .front, text: "06000628", boundingBox: CGRect(x: 0.03483929357087671, y: 0.6116530487876243, width: 0.23410048015377063, height: 0.07220841351677398)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000406")!, side: .front, text: "Name:", boundingBox: CGRect(x: 0.03921456614409495, y: 0.7623202658508099, width: 0.0916290085550417, height: 0.04264179005342372)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000407")!, side: .front, text: "MARIIA SHEVCHENKO", boundingBox: CGRect(x: 0.03750000140169128, y: 0.8176470593981457, width: 0.5583333227918555, height: 0.09176470588235297)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000408")!, side: .front, text: "Ezra Healthcare", boundingBox: CGRect(x: 0.7180232540225868, y: 0.07882352971542672, width: 0.2281976808538091, height: 0.04823529411764704)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000409")!, side: .front, text: "Health Plan", boundingBox: CGRect(x: 0.7179804172339115, y: 0.1393708272229892, width: 0.16578335342011918, height: 0.051073648789349724)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000410")!, side: .front, text: "Health Plan HMO", boundingBox: CGRect(x: 0.636627907530738, y: 0.30823529474372047, width: 0.324127908815374, height: 0.05882352941176472)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000411")!, side: .front, text: "Individual", boundingBox: CGRect(x: 0.7790697736608831, y: 0.39313984127042856, width: 0.18604650151544289, height: 0.055408971449908195)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000412")!, side: .front, text: "Member ID: EH5050001", boundingBox: CGRect(x: 0.6148255835192175, y: 0.5117647047705434, width: 0.34593022796156503, height: 0.047602049883674225)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000413")!, side: .front, text: "Issuer: 75240", boundingBox: CGRect(x: 0.7688953494703976, y: 0.5776470592275593, width: 0.19622093161153054, height: 0.045044232536764706)),
        ]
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

    /// An other card added as any shape, its photo wider than a card, with a title, a number and
    /// fields of each kind.
    static let insuranceCard = TestSupport.walletCard(
        id: "insurance",
        cardType: .other,
        frontImage: insuranceCardDocument.photo,
        template: .otherCard(WalletOtherCardTemplate(
            title: "Ezra Healthcare",
            number: "06000628",
            shape: .anyShape,
            additionalCopyableFields: ["Name": "MARIIA SHEVCHENKO", "Member ID": "EH5050001"],
            additionalNonCopyableFields: ["Plan": "Health Plan HMO Individual"]
        ))
    )

    /// An other card added as any shape: its photo keeps the sheet's proportions.
    static let certificateCard = TestSupport.walletCard(
        id: "certificate",
        cardType: .other,
        frontImage: certificateDocument.image,
        template: .otherCard(WalletOtherCardTemplate(title: "Vaccination certificate", number: "VC-2041-7783", shape: .anyShape))
    )

    /// The Fëanor card's front lying on the desk, clipped to an ID-1 card's corners: 3.18 mm on its
    /// 85.60 mm width.
    static let feanorPhoto = TestSupport.photoOnDesk(
        of: TestSupport.feanorCardFront,
        cornerRadius: TestSupport.cardInPhoto.width * 3.18 / 85.6
    )

    /// The text Vision recognized on the Fëanor card's front and back photos, recorded once so
    /// snapshots never run it. The specimen's number, 5412 7500 1234 9876, fails the Luhn check,
    /// so its last group reads 9875 here for Card details to fill the number.
    static let feanorRecognizedTexts: [RecognizedCardText] = [
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000200")!, side: .front, text: "Feanor nasjonalbank", boundingBox: CGRect(x: 0.17997809236854467, y: 0.09639099680680374, width: 0.51950816351477, height: 0.09223880064461598)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000201")!, side: .front, text: "5412 7500 1234", boundingBox: CGRect(x: 0.0791666773491615, y: 0.5260303703898199, width: 0.5708333027183439, height: 0.0989696270990269)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000202")!, side: .front, text: "VALID", boundingBox: CGRect(x: 0.3168604656831395, y: 0.7142857140465751, width: 0.0566860465116279, height: 0.02995391729855479)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000203")!, side: .front, text: "THRU", boundingBox: CGRect(x: 0.32122093066860463, y: 0.748847926037675, width: 0.05232558139534882, height: 0.02764976981405065)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000204")!, side: .front, text: "09/29", boundingBox: CGRect(x: 0.3996261466627743, y: 0.7229870093429284, width: 0.13534073105588984, height: 0.05633012850217345)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000205")!, side: .front, text: "9875", boundingBox: CGRect(x: 0.6976243167345996, y: 0.5366274728922275, width: 0.15707694913391856, height: 0.08342708165630086)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000206")!, side: .front, text: "ERIK SOLHEIM", boundingBox: CGRect(x: 0.06249999819222388, y: 0.8456221197548144, width: 0.2892441860465117, height: 0.05351020043428967)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000207")!, side: .front, text: "mastercard", boundingBox: CGRect(x: 0.7674418616071429, y: 0.8940092160440419, width: 0.19186046511627908, height: 0.04838709717458867)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000220")!, side: .back, text: "Fëanor nasjonalbank", boundingBox: CGRect(x: 0.122938527826087, y: 0.042755344489311176, width: 0.29085457271364323, height: 0.0451306413301662)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000221")!, side: .back, text: "Customer Service: +47 23 50 70 00 | fnb.no", boundingBox: CGRect(x: 0.5757121463362068, y: 0.05463182888954865, width: 0.3853073463268366, height: 0.028503562945368266)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000222")!, side: .back, text: "AUTHORIZED SIGNATURE", boundingBox: CGRect(x: 0.05097451025487259, y: 0.3467933492874109, width: 0.24887556221889057, height: 0.026128266033254133)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000223")!, side: .back, text: "CVV", boundingBox: CGRect(x: 0.7736131931141571, y: 0.3467933492874109, width: 0.040479760119940034, height: 0.026128266033254133)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000224")!, side: .back, text: "847", boundingBox: CGRect(x: 0.8080959517883916, y: 0.43705463216830676, width: 0.06296851574212892, height: 0.04750593824228033)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000225")!, side: .back, text: "NOT VALID UNLESS SIGNED", boundingBox: CGRect(x: 0.05097451105697154, y: 0.5368171022713777, width: 0.2698650674662669, height: 0.030878859857482177)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000226")!, side: .back, text: "This card is the property of Fëanor nasjonalbank and must be returned upon request.", boundingBox: CGRect(x: 0.04947526902548717, y: 0.8242280284798099, width: 0.6656671664167916, height: 0.030878859857482177)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000227")!, side: .back, text: "Use of this card constitutes acceptance of the Cardholder Agreement, which includes", boundingBox: CGRect(x: 0.05097451802848565, y: 0.8574821856591449, width: 0.6626686656671664, height: 0.030878859857482177)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000228")!, side: .back, text: "applicable fees, interest rates and other terms. For full terms, visit fnb.no/cards.", boundingBox: CGRect(x: 0.04947526757871056, y: 0.8907363419833729, width: 0.6251874062968517, height: 0.030878859857482177)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000229")!, side: .back, text: "mastercard®", boundingBox: CGRect(x: 0.8185907052754873, y: 0.914489310956057, width: 0.15442278860569714, height: 0.0332541567695962)),
    ]

    static func scannedSide(_ image: UIImage) -> ScannedCardSide {
        ScannedCardSide(
            document: ScannedDocument(
                image: image,
                originalImage: feanorPhoto,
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

    /// The specimen Taiwanese passport in `passportPhotoPage`, in the red and blue of its photo page.
    static let passportTemplate = WalletPassportTemplate(
        passportNumber: "B93472641",
        surname: "CHEN",
        givenNames: "PO-HAN",
        personalNumber: "A129384706",
        dateOfBirth: CardDate(text: "02/04/1994"),
        dateOfIssue: CardDate(text: "03/18/2021"),
        dateOfExpiry: CardDate(text: "03/18/2031"),
        authority: "Ministry of Foreign Affairs",
        issuingCountry: .region(Locale.Region("TW")),
        nationality: .region(Locale.Region("TW")),
        sex: "M",
        placeOfBirth: "Taipei City",
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:],
        primaryColor: HEXColorAsset(universal: HEXColor(hex: 0xA8323E)),
        secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0x4A6FA5)),
        textColor: HEXColorAsset(universal: HEXColor(hex: 0x1E2A3A))
    )

    /// The photo page of a specimen Taiwanese passport, as a photo cut out to the page, at scale 1.
    /// Its machine-readable lines fail their check digits, so the passport scan snapshots read it
    /// with the lines it should have (`PassportScan.photoPageLines`).
    static let passportPhotoPage = ScanFixtures.photo("taiwan-passport-photo-page")

    /// A two-page PDF, the card's front on the first page and its back on the second, each the size
    /// of a real card on an A4 sheet.
    static func twoPageFile() async throws -> ScanFilePages {
        let card = CGSize(width: 243, height: 153)
        return try await pdfFile(pages: [(TestSupport.feanorCardFront, card), (TestSupport.feanorCardBack, card)])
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
/// told otherwise. A view that looks the same in both appearances is recorded once, in light, as
/// `singleImageName`.
@MainActor
func recordSnapshot(
    displayScale: CGFloat? = nil,
    singleImageName: String? = nil,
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
        appearances: singleImageName.map { [SnapshotAppearance(style: .light, name: $0)] } ?? SnapshotAppearance.both,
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
    appearances: [SnapshotAppearance] = SnapshotAppearance.both,
    fileID: StaticString,
    file: StaticString,
    testName: String,
    line: UInt,
    column: UInt
) async throws {
    SnapshotArtifacts.redirect()
    for appearance in appearances {
        let style = appearance.style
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
            named: appearance.name,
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

/// An appearance a snapshot is recorded in, and the name its image gets.
private struct SnapshotAppearance {
    let style: UIUserInterfaceStyle
    let name: String

    static let both = [SnapshotAppearance(style: .light, name: "light"), SnapshotAppearance(style: .dark, name: "dark")]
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
    /// The Taiwanese passport saved from a photo of its photo page, with a facing page, a cover and
    /// a visa after it.
    static let passportWithPagesCard = TestSupport.walletCard(
        id: "passport-pages",
        cardType: .passport,
        frontImage: passportPhotoPage,
        template: .passport(passportTemplate)
    )

    /// The same passport with its photo page stored standing, turned a quarter clockwise, as a
    /// build before pages were always laid flat could store it.
    static let passportWithStandingPhotoPageCard: WalletCardWithImagesWithTemplate = {
        let photoPage = passportPhotoPage
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let standing = UIGraphicsImageRenderer(size: CGSize(width: photoPage.size.height, height: photoPage.size.width), format: format).image { context in
            context.cgContext.translateBy(x: photoPage.size.height, y: 0)
            context.cgContext.rotate(by: .pi / 2)
            photoPage.draw(at: .zero)
        }
        return TestSupport.walletCard(
            id: passportWithPagesCard.card.id.rawValue,
            cardType: .passport,
            frontImage: standing,
            template: .passport(passportTemplate)
        )
    }()

    /// The same passport stored with no extra pages.
    static let passportWithoutPagesCard = TestSupport.walletCard(
        id: "passport-no-pages",
        cardType: .passport,
        frontImage: passportPhotoPage,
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
