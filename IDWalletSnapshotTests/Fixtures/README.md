# Scanner fixtures

These files were generated once on the pinned iPhone 17 Pro / iOS 26.5 simulator from the same synthetic cards used by `SnapshotTests`.

- `scan-camera-{desk,front,back}.png`: portrait preview frames from the simulated camera at scene times 0 / 3 / 3 seconds.
- `scan-camera-booklet.png`: the portrait preview frame of the simulated camera's open passport (`SimulatedScanCamera.Document.passportBooklet`) at scene time 3 seconds.
- `scan-detections.json`: crop detections for `SnapshotTests.cardPhoto`, plus camera outlines converted into the preview images' pixel coordinates, with top-left origin and original corner ordering. The booklet's outline is the photo page as `PassportFrameReader` placed it in that frame, its corners top left, top right, bottom right, bottom left.
- `scan-enhanced-{front,back}.png`: the corresponding `ScanImageProcessing.adjusted` outputs with `ScanAdjustments.automatic`.

`ScanFixtures.swift` loads these files once. UI snapshot runs never regenerate them or run detection/enhancement. Refresh them deliberately when the synthetic input cards or intended displayed results change; algorithm correctness belongs in logic tests.
