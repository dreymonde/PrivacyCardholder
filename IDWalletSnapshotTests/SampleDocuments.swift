//
//  SampleDocuments.swift
//  IDWalletSnapshotTests
//
//  Photos of a driving licence and vehicle registrations for snapshots. The licence, front and
//  back, and the card-shaped registration are photos of specimens. The app draws no vehicle registration, so the
//  wide and square ones are made here.
//

import Testing
import UIKit
@testable import IDWallet

/// A document's photo, cut out to the document, with the text printed on it as text recognition
/// would report it.
struct SampleDocument {
    struct Line {
        let text: String
        let origin: CGPoint
        let fontSize: CGFloat
        var weight: UIFont.Weight = .semibold
    }

    let photo: UIImage
    let recognizedTexts: [RecognizedCardText]

    init(photo: UIImage, recognizedTexts: [RecognizedCardText]) {
        self.photo = photo
        self.recognizedTexts = recognizedTexts
    }

    /// At scale 1, like a photo. `firstTextNumber` keeps the texts' identifiers apart from other
    /// samples'.
    @MainActor
    init(size: CGSize, paper: UIColor, ink: UIColor, lines: [Line], firstTextNumber: Int, decoration: (CGContext) -> Void) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var texts: [RecognizedCardText] = []
        photo = UIGraphicsImageRenderer(size: size, format: format).image { context in
            paper.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            decoration(context.cgContext)
            for (index, line) in lines.enumerated() {
                let text = NSAttributedString(string: line.text, attributes: [
                    .font: UIFont.systemFont(ofSize: line.fontSize, weight: line.weight),
                    .foregroundColor: ink,
                ])
                text.draw(at: line.origin)
                let textSize = text.size()
                texts.append(RecognizedCardText(
                    id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", firstTextNumber + index))!,
                    side: .front,
                    text: line.text,
                    boundingBox: CGRect(
                        x: line.origin.x / size.width,
                        y: line.origin.y / size.height,
                        width: textSize.width / size.width,
                        height: textSize.height / size.height
                    )
                ))
            }
        }
        recognizedTexts = texts
    }

    func text(_ string: String) -> RecognizedCardText? {
        recognizedTexts.first { $0.text == string }
    }
}

extension SnapshotTests {
    static let drivingLicenceTemplate = WalletDrivingLicenceTemplate(
        licenceNumber: "UA12457896",
        fullName: "MARIIA SHEVCHENKO",
        dateOfBirth: CardDate(text: "14.06.2000"),
        dateOfIssue: CardDate(text: "22.05.2020"),
        dateOfExpiry: CardDate(text: "22.05.2030"),
        issuingCountry: .region(Locale.Region("UA")),
        categories: "B"
    )

    static let vehicleRegistrationTemplate = WalletVehicleRegistrationTemplate(
        plateNumber: "W 8274 FZ",
        vehicleIdentificationNumber: "WBA4Z5C08MFH91234",
        make: "BMW",
        model: "430i",
        owner: "Stefan Huber",
        issuingCountry: .region(Locale.Region("AT")),
        dateOfRegistration: CardDate(text: "15.04.2021"),
        documentNumber: "A0872456"
    )

    static let wideVehicleRegistrationTemplate = WalletVehicleRegistrationTemplate(
        plateNumber: "BA 123 XY",
        vehicleIdentificationNumber: "WVWZZZ1JZ3W386752",
        make: "Volkswagen",
        model: "Golf",
        owner: "ALEX MORGAN",
        issuingCountry: .region(Locale.Region("SK")),
        dateOfRegistration: CardDate(text: "05.03.2021"),
        documentNumber: "TP456789"
    )

    /// The front of a specimen Ukrainian driving licence, as a photo cut out to the card, at scale 1,
    /// with the text Vision read on it once on macOS (`.accurate`, no language correction), in its
    /// order and spelling.
    static let drivingLicence = SampleDocument(
        photo: ScanFixtures.photo("ukraine-driving-licence"),
        recognizedTexts: [
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000100")!, side: .front, text: "UA", boundingBox: CGRect(x: 0.03924418620663006, y: 0.09447004566027017, width: 0.0944767432359647, height: 0.08064516233537355)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000101")!, side: .front, text: "УКРАЇНА", boundingBox: CGRect(x: 0.30821327337547005, y: 0.058424423441540085, width: 0.17107345397213852, height: 0.06736167778128521)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000102")!, side: .front, text: "UKRAINE", boundingBox: CGRect(x: 0.31233190405206285, y: 0.12351255260582394, width: 0.15866952919098265, height: 0.04902752594836457)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000103")!, side: .front, text: "ПОСВІДЧЕННЯ ВОДІЯ", boundingBox: CGRect(x: 0.5552325532301808, y: 0.07324840759534645, width: 0.3706395405842119, height: 0.04887140885533292)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000104")!, side: .front, text: "DRIVING LICENCE", boundingBox: CGRect(x: 0.5541666717926759, y: 0.12500000108144393, width: 0.3083333292479815, height: 0.04605262902132268)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000105")!, side: .front, text: "2.", boundingBox: CGRect(x: 0.3502906977494568, y: 0.38709677514583085, width: 0.02325581419100886, height: 0.03456221011540439)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000106")!, side: .front, text: "ШЕВЧЕНКО", boundingBox: CGRect(x: 0.39825581343058464, y: 0.2649769583024404, width: 0.1729651148539471, height: 0.036866360156146305)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000107")!, side: .front, text: "SHEVCHENKO", boundingBox: CGRect(x: 0.399709304625331, y: 0.3110599086519752, width: 0.1889534864719294, height: 0.03456221011540439)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000108")!, side: .front, text: "МАРІЯ", boundingBox: CGRect(x: 0.4008953015138411, y: 0.37600234977414104, width: 0.09210474711345384, height: 0.038317880812723915)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000109")!, side: .front, text: "MARIIA", boundingBox: CGRect(x: 0.3997093007778977, y: 0.4239631346888415, width: 0.1002906993370618, height: 0.03456221011540439)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000110")!, side: .front, text: "3.", boundingBox: CGRect(x: 0.3502906977494568, y: 0.49769585217999146, width: 0.02325581419100886, height: 0.036866360156146305)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000111")!, side: .front, text: "14.06.2000", boundingBox: CGRect(x: 0.40116279227754253, y: 0.4930875578364804, width: 0.14970930066293825, height: 0.039170506147315765)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000112")!, side: .front, text: "KYIV", boundingBox: CGRect(x: 0.40116279104489655, y: 0.5368663602136752, width: 0.0625, height: 0.03456221011540439)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000113")!, side: .front, text: "4a. 22.05.2020", boundingBox: CGRect(x: 0.3488372136891466, y: 0.598726114196946, width: 0.20784883103377055, height: 0.041826879902250536)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000114")!, side: .front, text: "5.", boundingBox: CGRect(x: 0.3502906987528332, y: 0.6682027646684706, width: 0.024709300662938194, height: 0.036866360156146305)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000115")!, side: .front, text: "UA12457896", boundingBox: CGRect(x: 0.3982558188524903, y: 0.6658986172721573, width: 0.18168603368552338, height: 0.036866360156146416)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000116")!, side: .front, text: "Марим", boundingBox: CGRect(x: 0.4055232548417172, y: 0.744239631037343, width: 0.13808139867412356, height: 0.09447004638153522)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000117")!, side: .front, text: "9.", boundingBox: CGRect(x: 0.35174418578240263, y: 0.8594470052533577, width: 0.023255814191008806, height: 0.03456221011540439)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000118")!, side: .front, text: "B", boundingBox: CGRect(x: 0.4040697677223653, y: 0.8548387110933643, width: 0.02180232516573455, height: 0.041474652138485224)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000119")!, side: .front, text: "КИЇВ", boundingBox: CGRect(x: 0.5872093037058002, y: 0.4861751146745954, width: 0.0683139509944074, height: 0.04377880217922714)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000120")!, side: .front, text: "4b. 22.05.2030", boundingBox: CGRect(x: 0.6482558183403094, y: 0.598726114225748, width: 0.2078488310337705, height: 0.041826879902250425)),
        ]
    )

    /// The back of the specimen Ukrainian driving licence, as a photo cut out to the card, at scale
    /// 1, with the text Vision read on it once on macOS (`.accurate`, no language correction), in
    /// its order and spelling.
    static let drivingLicenceBack = SampleDocument(
        photo: ScanFixtures.photo("ukraine-driving-licence-back"),
        recognizedTexts: [
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000130")!, side: .back, text: "9.", boundingBox: CGRect(x: 0.3008720928329159, y: 0.05990783492944496, width: 0.02180232632544732, height: 0.034562210363844326)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000131")!, side: .back, text: "10.", boundingBox: CGRect(x: 0.45348837232928185, y: 0.05990783522749887, width: 0.03197674412881174, height: 0.036866357721434095)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000132")!, side: .back, text: "UA", boundingBox: CGRect(x: 0.04505813782391154, y: 0.07834101530467963, width: 0.0872093053017893, height: 0.07373271544286808)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000133")!, side: .back, text: "ПОСВІДЧЕННЯ ВОДІЯ", boundingBox: CGRect(x: 0.027541672453611978, y: 0.2924570663926258, width: 0.02470066685830393, height: 0.4265948648589277)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000134")!, side: .back, text: "DRII/ING LICENCE", boundingBox: CGRect(x: 0.058139525152679464, y: 0.35483871629234087, width: 0.02034885652603642, height: 0.359446987783982)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000135")!, side: .back, text: "14.", boundingBox: CGRect(x: 0.09883720952806867, y: 0.4930875583970262, width: 0.030523255871188246, height: 0.03225806300625478)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000136")!, side: .back, text: "ТAK", boundingBox: CGRect(x: 0.14244186097612843, y: 0.4746543775447869, width: 0.03924418541692917, height: 0.03225806495650907)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000137")!, side: .back, text: "YES", boundingBox: CGRect(x: 0.14098837205807252, y: 0.5161290329512364, width: 0.04069767367455268, height: 0.02764976829107557)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000138")!, side: .back, text: "A1", boundingBox: CGRect(x: 0.21366279054473916, y: 0.11290322680090248, width: 0.03343023238643525, height: 0.036866357721433984)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000139")!, side: .back, text: "A", boundingBox: CGRect(x: 0.2165697674858519, y: 0.16820276549780133, width: 0.018895348579652832, height: 0.034562210363844326)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000140")!, side: .back, text: "B1", boundingBox: CGRect(x: 0.2180232555827525, y: 0.22580645146551725, width: 0.02906976761356475, height: 0.02995391759891941)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000141")!, side: .back, text: "B", boundingBox: CGRect(x: 0.21802325580244047, y: 0.27880184286736753, width: 0.01744186032202935, height: 0.03225806495650907)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000142")!, side: .back, text: "C1", boundingBox: CGRect(x: 0.215116278953036, y: 0.32949308818997425, width: 0.03197674412881174, height: 0.036866357721434095)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000143")!, side: .back, text: "C", boundingBox: CGRect(x: 0.21656976749796425, y: 0.38018433235922333, width: 0.01889534857965286, height: 0.03456221036384444)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000144")!, side: .back, text: "D1", boundingBox: CGRect(x: 0.21802325559596605, y: 0.4331797233433974, width: 0.02906976761356478, height: 0.02995391759891941)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000145")!, side: .back, text: "D", boundingBox: CGRect(x: 0.21802325594778932, y: 0.4815668202867225, width: 0.01744186032202935, height: 0.03225806495650896)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000146")!, side: .back, text: "BE", boundingBox: CGRect(x: 0.21656976787564505, y: 0.529953917690421, width: 0.03488372064405873, height: 0.03225806300625478)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000147")!, side: .back, text: "C1E", boundingBox: CGRect(x: 0.218023255442769, y: 0.5806451609421244, width: 0.04651162916614163, height: 0.03225806495650896)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000148")!, side: .back, text: "CE", boundingBox: CGRect(x: 0.2165697675231888, y: 0.6290322585277551, width: 0.04069767367455268, height: 0.03456221036384444)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000149")!, side: .back, text: "D1E", boundingBox: CGRect(x: 0.21802325572125694, y: 0.6797235029978013, width: 0.04796511742376511, height: 0.03456221036384444)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000150")!, side: .back, text: "DE", boundingBox: CGRect(x: 0.21802325571408215, y: 0.7327188938914331, width: 0.03343023238643522, height: 0.03225806495650907)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000151")!, side: .back, text: "T", boundingBox: CGRect(x: 0.2165697674649543, y: 0.7834101387696908, width: 0.01744186032202935, height: 0.034562210363844326)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000152")!, side: .back, text: "22.05.2020", boundingBox: CGRect(x: 0.4185673040223535, y: 0.2808077663795886, width: 0.10908632339969754, height: 0.035158660514223006)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000153")!, side: .back, text: "UA12457896", boundingBox: CGRect(x: 0.04215115872437349, y: 0.9101382497575939, width: 0.17441861060357863, height: 0.03456221036384444)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000154")!, side: .back, text: "11.", boundingBox: CGRect(x: 0.5988372091583338, y: 0.059907834564621565, width: 0.029069767613564723, height: 0.03456221036384444)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000155")!, side: .back, text: "12.", boundingBox: CGRect(x: 0.7965116276691213, y: 0.062211982433285185, width: 0.031976744128811685, height: 0.03456221036384444)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000156")!, side: .back, text: "22.05.2030", boundingBox: CGRect(x: 0.5580964889708235, y: 0.28075720236304524, width: 0.11055120652721773, height: 0.035259788996846675)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000157")!, side: .back, text: "ПК «Україна». Зам. 23-0000, 2024 р.", boundingBox: CGRect(x: 0.6860465114933567, y: 0.9304703473636234, width: 0.2718023287865423, height: 0.030674846625766805)),
        ]
    )

    /// The front of a specimen Austrian vehicle registration card, as a photo cut out to the card,
    /// at scale 1, with the text Vision read on it once on macOS (`.accurate`, no language
    /// correction), in its order and spelling.
    static let vehicleRegistration = SampleDocument(
        photo: ScanFixtures.photo("austria-vehicle-registration"),
        recognizedTexts: [
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000500")!, side: .front, text: "A", boundingBox: CGRect(x: 0.14534883667820564, y: 0.11494252881826239, width: 0.021802326512774778, height: 0.0390804592140499)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000501")!, side: .front, text: "A", boundingBox: CGRect(x: 0.07994186050886429, y: 0.6988505747178889, width: 0.010174418371806312, height: 0.01839080421939454)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000502")!, side: .front, text: "Plate Number", boundingBox: CGRect(x: 0.09738372210992356, y: 0.6985446983312726, width: 0.07412790313480407, height: 0.018711018711018768)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000503")!, side: .front, text: "First Registration", boundingBox: CGRect(x: 0.09738372155011552, y: 0.7214137210714848, width: 0.09011627557709465, height: 0.02111501455802678)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000504")!, side: .front, text: "Registration Date", boundingBox: CGRect(x: 0.10029069850611061, y: 0.7448275862095689, width: 0.09447674488458108, height: 0.02068965499465525)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000505")!, side: .front, text: "Owner Details", boundingBox: CGRect(x: 0.09447674376083684, y: 0.7701149427945173, width: 0.08139534697445044, height: 0.018866346680448842)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000506")!, side: .front, text: "D Vehicle Details", boundingBox: CGRect(x: 0.07994186235608473, y: 0.7931034481578447, width: 0.10174418371806308, height: 0.020825865858557835)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000507")!, side: .front, text: "VIN", boundingBox: CGRect(x: 0.08866279208444434, y: 0.8206896557300403, width: 0.03197674238149889, height: 0.016091953444133944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000508")!, side: .front, text: "Mass", boundingBox: CGRect(x: 0.10029069823772434, y: 0.8436781613239102, width: 0.029069765346256757, height: 0.016091953444133944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000509")!, side: .front, text: "G", boundingBox: CGRect(x: 0.08139534895372133, y: 0.8666666667549446, width: 0.008720929854185253, height: 0.016091953444133944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000510")!, side: .front, text: "Kerb Mass", boundingBox: CGRect(x: 0.09302325510709095, y: 0.8666666670710366, width: 0.06686046430132209, height: 0.016091953444133944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000511")!, side: .front, text: "Engine", boundingBox: CGRect(x: 0.09882151226127656, y: 0.8918667490931274, width: 0.040729067144118586, height: 0.018565352394278478)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000512")!, side: .front, text: "J Category", boundingBox: CGRect(x: 0.079941861873581, y: 0.9168399171133221, width: 0.07122092860264416, height: 0.021091117184771746)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000513")!, side: .front, text: "Card No. A0872456", boundingBox: CGRect(x: 0.7877906967094112, y: 0.015592514792382328, width: 0.18895348976916215, height: 0.039579899048359124)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000514")!, side: .front, text: "REPUBLIC OF AUSTRIA", boundingBox: CGRect(x: 0.25872093804175794, y: 0.0436590440319824, width: 0.3546511432317298, height: 0.043697277870098916)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000515")!, side: .front, text: "VEHICLE REGISTRATION CARD", boundingBox: CGRect(x: 0.2587209266495222, y: 0.10344827562756653, width: 0.47093024466607203, height: 0.044160872635871096)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000516")!, side: .front, text: "PART 1 - REGISTRATION CERTIFICATE", boundingBox: CGRect(x: 0.2630814039282395, y: 0.1609195406937971, width: 0.4040697553339279, height: 0.032427652957781494)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000517")!, side: .front, text: "A", boundingBox: CGRect(x: 0.2311046510610107, y: 0.24137930985702272, width: 0.013081395407048418, height: 0.027586207320437373)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000518")!, side: .front, text: "Plate Number", boundingBox: CGRect(x: 0.28343023594307637, y: 0.24116424083692778, width: 0.09883720417973879, height: 0.023203575189792658)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000519")!, side: .front, text: "Date of First Registration", boundingBox: CGRect(x: 0.2834302313668526, y: 0.2896551722938042, width: 0.16569767348722525, height: 0.027586207320437373)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000520")!, side: .front, text: "C.1.1 Surname", boundingBox: CGRect(x: 0.23110465384064993, y: 0.33563218354350366, width: 0.11918604092335139, height: 0.025287356545176665)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000521")!, side: .front, text: "C.1.2 Given Name(s)", boundingBox: CGRect(x: 0.23255813993961305, y: 0.3770114940046331, width: 0.15552325511541892, height: 0.027586207320437373)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000522")!, side: .front, text: "C.1.3 Address", boundingBox: CGRect(x: 0.23255814106176328, y: 0.42068965484552856, width: 0.11337209185903149, height: 0.027586207320437373)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000523")!, side: .front, text: "C.4", boundingBox: CGRect(x: 0.23255814010235346, y: 0.49655172511591017, width: 0.027616278080176776, height: 0.02988505611300718)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000524")!, side: .front, text: "Owner", boundingBox: CGRect(x: 0.28627372302323456, y: 0.49850438485271686, width: 0.04954557844347213, height: 0.023680885219772185)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000525")!, side: .front, text: "D.1", boundingBox: CGRect(x: 0.232558140727676, y: 0.542528735376837, width: 0.03488371941674101, height: 0.025287356545176665)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000526")!, side: .front, text: "Make", boundingBox: CGRect(x: 0.2848539287663515, y: 0.5401137796301233, width: 0.03930376958972198, height: 0.025519567319112535)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000527")!, side: .front, text: "D.3", boundingBox: CGRect(x: 0.23255813969451658, y: 0.5816091951469519, width: 0.029069767849338984, height: 0.025287356545176665)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000528")!, side: .front, text: "Commercial Description", boundingBox: CGRect(x: 0.28197674604259115, y: 0.5816091951469519, width: 0.1671511632563874, height: 0.025459411486270733)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000529")!, side: .front, text: "E Vehicle Identification Number (VIN)", boundingBox: CGRect(x: 0.2325581484097643, y: 0.6252873564630438, width: 0.23546510230837842, height: 0.025440294380743134)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000530")!, side: .front, text: "F.1 Permitted Total Mass", boundingBox: CGRect(x: 0.23255813819559804, y: 0.6642411638169298, width: 0.18749999999999997, height: 0.025414008856315395)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000531")!, side: .front, text: "Mass in Running Order", boundingBox: CGRect(x: 0.2848837222995718, y: 0.7011494259518164, width: 0.1468023265127748, height: 0.027586205337746472)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000532")!, side: .front, text: "P.1", boundingBox: CGRect(x: 0.23255813953481205, y: 0.7379310345466777, width: 0.026162790814096865, height: 0.027586207320437373)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000533")!, side: .front, text: "P.2", boundingBox: CGRect(x: 0.23255813973830045, y: 0.7770114941035476, width: 0.026162790814096865, height: 0.022988505769915957)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000534")!, side: .front, text: "P.3", boundingBox: CGRect(x: 0.23255813951300972, y: 0.813793103652699, width: 0.026162790814096865, height: 0.025287356545176665)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000535")!, side: .front, text: "J", boundingBox: CGRect(x: 0.23401162802348877, y: 0.8528735631776589, width: 0.008720929854185239, height: 0.018390804219394652)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000536")!, side: .front, text: "D.2", boundingBox: CGRect(x: 0.2325581402269382, y: 0.8896551721871818, width: 0.027616278080176776, height: 0.025287356545176776)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000537")!, side: .front, text: "Engine Capacity", boundingBox: CGRect(x: 0.28052325847350074, y: 0.7379310349173336, width: 0.10901162255154506, height: 0.027586205337746472)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000538")!, side: .front, text: "Engine Power", boundingBox: CGRect(x: 0.2789410552757504, y: 0.7735079357875675, width: 0.09909463116503142, height: 0.02999562285298374)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000539")!, side: .front, text: "Fuel", boundingBox: CGRect(x: 0.28488372054480726, y: 0.811494252977111, width: 0.029069767849338957, height: 0.022988505769916068)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000540")!, side: .front, text: "Vehicle Category", boundingBox: CGRect(x: 0.28441897041948533, y: 0.8468847355246149, width: 0.11579766861722851, height: 0.03078137316475782)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000541")!, side: .front, text: "Type / Variant / Version", boundingBox: CGRect(x: 0.283430234509828, y: 0.8873563219029997, width: 0.15988371441057658, height: 0.027586207320437373)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000542")!, side: .front, text: "W 8274 FZ", boundingBox: CGRect(x: 0.4766922271356957, y: 0.23173418422444114, width: 0.13382484656306393, height: 0.03997990693471043)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000543")!, side: .front, text: "15.04.2021", boundingBox: CGRect(x: 0.47965116466899493, y: 0.2827586208234081, width: 0.10901162255154506, height: 0.034482757663528596)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000544")!, side: .front, text: "Huber", boundingBox: CGRect(x: 0.4796511616924538, y: 0.3264367824176344, width: 0.06395348976916215, height: 0.02988505611300707)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000545")!, side: .front, text: "Stefan", boundingBox: CGRect(x: 0.47962782335343945, y: 0.3676906644201713, width: 0.06400016724593993, height: 0.03013591211203981)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000546")!, side: .front, text: "Alser Straße 24/8", boundingBox: CGRect(x: 0.4796511651175693, y: 0.40919540312225866, width: 0.15406976534625677, height: 0.03467154155897756)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000547")!, side: .front, text: "1090 Vienna", boundingBox: CGRect(x: 0.4796511648570882, y: 0.4480249479608298, width: 0.11046511232070727, height: 0.03014553014553023)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000548")!, side: .front, text: "Yes", boundingBox: CGRect(x: 0.4796511627643012, y: 0.4919540234185922, width: 0.0334302321506611, height: 0.02988505611300729)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000549")!, side: .front, text: "BMW", boundingBox: CGRect(x: 0.47965116286807374, y: 0.5333333337634198, width: 0.052325581628193674, height: 0.02988505611300707)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000550")!, side: .front, text: "430i", boundingBox: CGRect(x: 0.47965116280494585, y: 0.5724137934837265, width: 0.0421511632563874, height: 0.02988505611300718)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000551")!, side: .front, text: "WBA4Z5C08MFH91234", boundingBox: CGRect(x: 0.5261627860214467, y: 0.6183908054902943, width: 0.19476744884581088, height: 0.02988505611300718)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000552")!, side: .front, text: "2,140 kg", boundingBox: CGRect(x: 0.5275954794095252, y: 0.6573568598639862, width: 0.07562299413005191, height: 0.03471156812259413)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000553")!, side: .front, text: "1,620 kg", boundingBox: CGRect(x: 0.5276162799772804, y: 0.6942528742480384, width: 0.07558139290396626, height: 0.03678160843878919)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000554")!, side: .front, text: "1,998 cm3", boundingBox: CGRect(x: 0.5273366461151605, y: 0.729230734692637, width: 0.09086277478636096, height: 0.03642526337114049)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000555")!, side: .front, text: "180 kW", boundingBox: CGRect(x: 0.5289421809599956, y: 0.7671018602526702, width: 0.06566214874347676, height: 0.031313521450621606)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000556")!, side: .front, text: "Petrol", boundingBox: CGRect(x: 0.5290697677978218, y: 0.8068965521587129, width: 0.052325581628193674, height: 0.027586205337746472)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000557")!, side: .front, text: "M1 (Passenger Car)", boundingBox: CGRect(x: 0.5290697688731164, y: 0.843678161096096, width: 0.15697674488458102, height: 0.03262121513826688)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000558")!, side: .front, text: "G22 / 11AV /4301", boundingBox: CGRect(x: 0.5276162834607505, y: 0.8804573804066768, width: 0.14970929603877026, height: 0.03222453222453214)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000559")!, side: .front, text: "Date of Registration", boundingBox: CGRect(x: 0.6787790730124482, y: 0.28690228655424277, width: 0.13953487766696393, height: 0.030339092326015615)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000560")!, side: .front, text: "15.04.2021", boundingBox: CGRect(x: 0.839971393548162, y: 0.28379860994446626, width: 0.10784790960196755, height: 0.03470163087587097)),
        ]
    )

    /// A registration certificate on a sheet wider than a card, as one scanned with Card
    /// proportions off is stored.
    @MainActor
    static let wideVehicleRegistration = SampleDocument(
        size: CGSize(width: 900, height: 420),
        paper: UIColor(red: 0.86, green: 0.91, blue: 0.87, alpha: 1),
        ink: UIColor(red: 0.13, green: 0.22, blue: 0.20, alpha: 1),
        lines: [
            SampleDocument.Line(text: "REGISTRATION CERTIFICATE", origin: CGPoint(x: 50, y: 36), fontSize: 30, weight: .bold),
            SampleDocument.Line(text: "SK", origin: CGPoint(x: 790, y: 32), fontSize: 36, weight: .bold),
            SampleDocument.Line(text: "BA 123 XY", origin: CGPoint(x: 66, y: 112), fontSize: 46, weight: .bold),
            SampleDocument.Line(text: "Volkswagen", origin: CGPoint(x: 400, y: 104), fontSize: 30),
            SampleDocument.Line(text: "Golf", origin: CGPoint(x: 400, y: 150), fontSize: 30),
            SampleDocument.Line(text: "WVWZZZ1JZ3W386752", origin: CGPoint(x: 50, y: 222), fontSize: 30),
            SampleDocument.Line(text: "ALEX MORGAN", origin: CGPoint(x: 50, y: 284), fontSize: 30),
            SampleDocument.Line(text: "05.03.2021", origin: CGPoint(x: 50, y: 346), fontSize: 28),
            SampleDocument.Line(text: "TP 456789", origin: CGPoint(x: 400, y: 346), fontSize: 28),
        ],
        firstTextNumber: 200,
        decoration: { context in
            UIColor(red: 0.13, green: 0.22, blue: 0.20, alpha: 1).setStroke()
            let plate = UIBezierPath(roundedRect: CGRect(x: 50, y: 100, width: 300, height: 80), cornerRadius: 10)
            plate.lineWidth = 4
            plate.stroke()
        }
    )

    /// A registration certificate on a square sheet, the tallest a card gets in the wallet.
    @MainActor
    static let squareRegistration = SampleDocument(
        size: CGSize(width: 800, height: 800),
        paper: UIColor(red: 0.93, green: 0.90, blue: 0.82, alpha: 1),
        ink: UIColor(red: 0.24, green: 0.20, blue: 0.13, alpha: 1),
        lines: [
            SampleDocument.Line(text: "REGISTRATION CERTIFICATE", origin: CGPoint(x: 50, y: 50), fontSize: 34, weight: .bold),
            SampleDocument.Line(text: "KE 456 ZZ", origin: CGPoint(x: 66, y: 162), fontSize: 52, weight: .bold),
            SampleDocument.Line(text: "Skoda", origin: CGPoint(x: 50, y: 300), fontSize: 36),
            SampleDocument.Line(text: "Octavia", origin: CGPoint(x: 50, y: 362), fontSize: 36),
            SampleDocument.Line(text: "TMBZZZ1Z2B2123456", origin: CGPoint(x: 50, y: 470), fontSize: 36),
            SampleDocument.Line(text: "ALEX MORGAN", origin: CGPoint(x: 50, y: 560), fontSize: 36),
            SampleDocument.Line(text: "12.06.2019", origin: CGPoint(x: 50, y: 690), fontSize: 32),
        ],
        firstTextNumber: 300,
        decoration: { context in
            UIColor(red: 0.24, green: 0.20, blue: 0.13, alpha: 1).setStroke()
            let plate = UIBezierPath(roundedRect: CGRect(x: 50, y: 148, width: 330, height: 92), cornerRadius: 12)
            plate.lineWidth = 4
            plate.stroke()
        }
    )

    @MainActor
    static let squareRegistrationCard = TestSupport.walletCard(
        id: "square-registration",
        cardType: .vehicleRegistration,
        frontImage: SnapshotTests.squareRegistration.photo,
        template: .vehicleRegistration(WalletVehicleRegistrationTemplate(
            plateNumber: "KE 456 ZZ",
            vehicleIdentificationNumber: "TMBZZZ1Z2B2123456",
            make: "Skoda",
            model: "Octavia",
            owner: "ALEX MORGAN",
            issuingCountry: .region(Locale.Region("SK")),
            dateOfRegistration: CardDate(text: "12.06.2019")
        ))
    )

    /// A registration whose back is a card-shaped sheet, unlike its wide front.
    @MainActor
    static let vehicleRegistrationWithBackCard = TestSupport.walletCard(
        id: "vehicle-registration-back",
        cardType: .vehicleRegistration,
        frontImage: SnapshotTests.wideVehicleRegistration.photo,
        backImage: SnapshotTests.drivingLicence.photo,
        template: .vehicleRegistration(SnapshotTests.wideVehicleRegistrationTemplate)
    )

    static let drivingLicenceCard = TestSupport.walletCard(
        id: "driving-licence",
        cardType: .driversLicense,
        frontImage: SnapshotTests.drivingLicence.photo,
        backImage: SnapshotTests.drivingLicenceBack.photo,
        template: .drivingLicence(SnapshotTests.drivingLicenceTemplate)
    )

    static let vehicleRegistrationCard = TestSupport.walletCard(
        id: "vehicle-registration",
        cardType: .vehicleRegistration,
        frontImage: SnapshotTests.vehicleRegistration.photo,
        template: .vehicleRegistration(SnapshotTests.vehicleRegistrationTemplate)
    )
}
