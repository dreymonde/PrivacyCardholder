# Scanner fixtures

Stored inputs for the scan snapshots, so a snapshot run never runs the camera, Vision or image enhancement.

- `scan-camera-desk.png`: the simulated camera's portrait preview frame of its empty desk, at scene time 0, on the pinned iPhone 17 Pro / iOS 26.5 simulator.
- `scan-camera-{front,back}.png`: the Fëanor card's front and back photos (`IDWalletTestSupport/Fixtures/feanor-payment-card-{front,back}.png`), clipped to an ID-1 card's corners and placed on the desk frame at the front and back outlines in `scan-detections.json`, with a perspective transform and the simulated camera's shadow.
- `scan-camera-booklet.png`: the simulated camera's open passport (`SimulatedScanCamera.drawBooklet()`) with `taiwan-passport-photo-page.png` drawn over its photo page (`SimulatedScanCamera.photoPageInBooklet`), placed on `scan-camera-desk.png` where the simulated camera shows the booklet at scene time 3 seconds, with the same perspective and shadow.
- `scan-detections.json`: `crop` holds every rectangle `VisionRectangleDetector.allRectangles(in:)` found in `SnapshotTests.feanorPhoto`, in its pixels with the origin at the top left. The camera outlines are in the preview images' pixel coordinates, with the origin at the top left and the original corner ordering: the front and back ones are where the simulated camera outlined its drawn card at scene time 3 seconds, and the Fëanor photos were placed there. The booklet's outline is the photo page as `PassportFrameReader` placed it in that frame, its corners top left, top right, bottom right, bottom left.
- `scan-enhanced-{front,back}.png`: the Fëanor front and back photos through `ScanImageProcessing.adjusted` with `ScanAdjustments.automatic`.

`ScanFixtures.swift` loads these files once. UI snapshot runs never regenerate them or run detection/enhancement. Refresh them deliberately when the input cards or intended displayed results change; algorithm correctness belongs in logic tests.
