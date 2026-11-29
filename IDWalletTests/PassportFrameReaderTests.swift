//
//  PassportFrameReaderTests.swift
//  IDWalletTests
//

import Foundation
import QuartzCore
import Testing
@testable import IDWallet

@MainActor
@Suite("Reading the photo page in the camera's frames")
struct PassportFrameReaderTests {
    private static func simulatedCamera() -> SimulatedScanCamera {
        let camera = SimulatedScanCamera(previewLayer: CALayer(), frameQueue: DispatchQueue(label: "PassportFrameReaderTests.frames"))
        camera.document = .passportBooklet
        return camera
    }

    @Test("In a frame of the open booklet, the lines read with every check passing and the photo page is outlined, not the booklet")
    func bookletFrameReadsThePhotoPage() throws {
        let camera = Self.simulatedCamera()
        let time = 3.0
        let frame = try #require(camera.frame(at: time))

        let reading = PassportFrameReader.read(frame, today: PassportPhotoPageReadingTests.today)

        let zone = try #require(reading.machineReadableZone)
        #expect(zone.passesAllChecks)
        #expect(zone.lines == SimulatedScanCamera.photoPageLines)
        #expect(reading.seesPage)
        let photoPage = try #require(reading.photoPage)
        let drawnPhotoPage = try #require(camera.photoPageCornersInFrame(at: time))
        let tolerance = CGFloat(CVPixelBufferGetHeight(frame)) * 0.015
        for (corner, drawnCorner) in zip(photoPage.corners, drawnPhotoPage.corners) {
            #expect(corner.distance(to: drawnCorner) < tolerance, "\(corner) is \(corner.distance(to: drawnCorner)) from \(drawnCorner)")
        }
    }

    @Test("A frame of the desk alone reads nothing and shows no page")
    func emptyFrameReadsNothing() throws {
        let frame = try #require(Self.simulatedCamera().frame(at: 0))

        let reading = PassportFrameReader.read(frame, today: PassportPhotoPageReadingTests.today)

        #expect(reading.machineReadableZone == nil)
        #expect(reading.photoPage == nil)
        #expect(!reading.seesPage)
    }
}
