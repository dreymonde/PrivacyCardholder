//
//  LockRelease.swift
//  IDWalletTests
//

import DependenciesTestSupport
import PhotosUI
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// A lock takes the unlocked window down, and with it everything shown while unlocked. The
    /// window is put up, locked and taken down by `UnlockedWindowPresenter` in SwiftUI, the way
    /// `ContentView` shows it.
    @MainActor
    @Suite(
        "Lock release",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seed([TestSupport.northwindCard], in: $0.defaultDatabase)
            $0.locale = Locale(identifier: "en_GB")
            $0.continuousClock = NonYieldingImmediateClock()
        }
    )
    struct LockRelease {
        /// The host app doesn't clear the export folder at launch under tests, so exports a crashed
        /// run left behind would be taken for this test's.
        init() {
            CardExportFiles.removeAll()
        }

        /// What can be on screen when a lock comes.
        enum Shown: CaseIterable {
            case nothing
            case fullScreenFromStack
            case deleteConfirmationFromStack
            case cardPage
            case fullScreenFromCardPage
            case deleteConfirmationFromCardPage
            case exportWithShareSheet
            case exportWithShareSheetFromCardPage
            case editSheetWithScanFlowFromCardPage
            case newPageScanFlowFromCardPage
            case editSheetTyping
            case addCardSheet
            case camera
            case photoPicker
            case documentPicker
            case photoPickerFromStack
            case documentPickerFromStack
            case photoPickerFromCardPage
            case documentPickerFromCardPage
            case settings
            case settingsPage
            case manualEntry
            case manualEntryColourPicker
            case editTypedCard
        }

        /// In the foreground the lock comes first and the removal once the cards are back in the
        /// lock screen's stack; in the background the removal comes alone.
        enum LockPath: CaseIterable {
            case foreground
            case background
        }

        /// A foreground lock with a picker open takes the window down at once, as the removal
        /// alone does, so the pickers, which the system takes down out of process, run only with
        /// the removal alone.
        nonisolated static let cases: [(Shown, LockPath)] = Shown.allCases.flatMap { shown in
            switch shown {
            case .photoPicker, .documentPicker, .photoPickerFromStack, .documentPickerFromStack, .photoPickerFromCardPage, .documentPickerFromCardPage:
                [(shown, LockPath.background)]
            default:
                LockPath.allCases.map { (shown, $0) }
            }
        }

        /// What `ContentView` decides from the user database's state.
        @MainActor
        @Observable
        final class Presentation {
            var isPresented = true
            var isLocked = false
            let walletPresentation = WalletPresentation()
        }

        private struct Host: View {
            let presentation: Presentation

            var body: some View {
                if presentation.isPresented {
                    UnlockedWindowPresenter(isLocked: presentation.isLocked)
                        .ignoresSafeArea()
                        .environment(presentation.walletPresentation)
                }
            }
        }

        /// The lock screen hides its placeholders in the update that puts the window up. Cards
        /// drawn on a later layout pass would leave the window empty in between.
        @Test("The unlocked window goes up with the wallet's cards already drawn")
        func goesUpWithCardsDrawn() async throws {
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, _ in
                hostingController.view.layoutIfNeeded()
                let anchorView = try #require(hostingController.view.descendants(of: UnlockedWindowPresenter.AnchorView.self).first)
                let window = try #require(anchorView.unlockedWindow)
                defer { window.remove() }
                let stackView = try #require(window.rootViewController?.view.descendants(of: WalletCardStackUIView.self).first)
                #expect(stackView.items.count == 1)
                let cardViews = stackView.descendants(of: WalletCardUIView.self).filter { $0.item != nil }
                #expect(cardViews.count == 1)
                #expect(window.backgroundColor == AppPalette.background)
                #expect(presentation.walletPresentation.unlockedWindow === window)
            }
        }

        /// Everything shown goes, whatever it was. With nothing open over the wallet, a lock in
        /// the foreground leaves the window up below the lock screen for the cards' way back;
        /// with anything open, it takes the window down at once. Either way the lock screen takes
        /// the key window, touches and VoiceOver at the lock. The wallet, which holds the cards,
        /// goes within half the lock animation's length of the removal. What presented a picker
        /// or the share sheet, which run out of process, is let go once the system has taken them
        /// down. UIKit's keyboard tracking can keep the window itself, so it must be left empty.
        /// Exported files are deleted with the window.
        @Test("A lock takes the unlocked window down and releases everything shown in it", arguments: cases)
        func releasesEverything(shown: Shown, path: LockPath) async throws {
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, lockScreenWindow in
                let (anchorView, window) = try Self.putUp(in: hostingController)
                defer { window.remove() }
                let wallet = NSHashTable<AnyObject>.weakObjects()
                let presented = NSHashTable<AnyObject>.weakObjects()
                do {
                    let rootViewController = try #require(window.rootViewController)
                    let stackViewController = try await Self.loadedStack(in: window)
                    let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                    for object in try await Self.show(shown, over: stackViewController) {
                        presented.add(object)
                    }
                    let navigationController = try #require(stackViewController.navigationController)
                    for object in [rootViewController, rootViewController.view, navigationController, stackView] + navigationController.viewControllers as [AnyObject] {
                        wallet.add(object)
                    }
                    #expect(window.isShowingMoreThanWallet == (shown != .nothing))
                    #expect(window.isUserInteractionEnabled && !window.accessibilityElementsHidden)
                    #expect(!lockScreenWindow.isUserInteractionEnabled && lockScreenWindow.accessibilityElementsHidden)
                    if shown == .camera {
                        #expect(UIApplication.shared.isIdleTimerDisabled)
                    }
                    if shown == .exportWithShareSheet || shown == .exportWithShareSheetFromCardPage {
                        try #require(FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path))
                    }

                    switch path {
                    case .foreground:
                        presentation.isLocked = true
                        if shown == .nothing {
                            try await TestSupport.waitUntil({ stackViewController.isLocked }, "The lock did not reach the stack", timeout: .seconds(1))
                            #expect(!window.isHidden && window.windowLevel < lockScreenWindow.windowLevel)
                            #expect(!window.isUserInteractionEnabled && window.accessibilityElementsHidden)
                        } else {
                            try await TestSupport.waitUntil(
                                { window.isHidden },
                                "A lock with something open did not take the window down",
                                timeout: .seconds(LockScreen.walletRemovalDelay)
                            )
                            #expect(!FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path))
                            #expect(anchorView.backgroundColor == AppPalette.background)
                            #expect(lockScreenWindow.rootViewController?.view.backgroundColor == AppPalette.background)
                        }
                        #expect(lockScreenWindow.isKeyWindow)
                        #expect(lockScreenWindow.isUserInteractionEnabled && !lockScreenWindow.accessibilityElementsHidden)
                        #expect(!(presented.allObjects + wallet.allObjects).contains { ($0 as? UIResponder)?.isFirstResponder == true })
                        presentation.isPresented = false
                    case .background:
                        presentation.isPresented = false
                    }
                }

                try await TestSupport.waitUntil(
                    { wallet.allObjects.isEmpty },
                    "The wallet outlived the lock",
                    timeout: .seconds(LockedCardStackGeometry.lockTransitionDuration / 2)
                )
                try await TestSupport.waitUntil({ presented.allObjects.isEmpty }, "What the wallet presented outlived the lock", timeout: .seconds(5))
                #expect(window.isHidden && window.rootViewController == nil)
                #expect(lockScreenWindow.isKeyWindow)
                #expect(lockScreenWindow.isUserInteractionEnabled && !lockScreenWindow.accessibilityElementsHidden)
                #expect(!UIApplication.shared.isIdleTimerDisabled)
                #expect(!FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path))
            }
        }

        /// The lock lands straight after Share, while the files are written. It is applied to the
        /// anchor the way SwiftUI's update applies it, but at once rather than on SwiftUI's next
        /// update, which could come after the write.
        @Test("A lock while Share writes the files leaves no files and opens no share sheet")
        func lockWhileExportWrites() async throws {
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, _ in
                CardExportFiles.removeAll()
                let (anchorView, window) = try Self.putUp(in: hostingController)
                defer { window.remove() }
                weak var weakExportController: UIViewController?
                do {
                    let stackViewController = try await Self.loadedStack(in: window)
                    let exportController = try #require(CardExportNavigationController(walletCard: TestSupport.northwindCard))
                    stackViewController.present(exportController, animated: false)
                    try await Self.waitUntilPresented(exportController)
                    weakExportController = exportController
                    let exportScreen = exportController.exportViewController
                    exportScreen.share(animated: false)
                    let shareTask = try #require(exportScreen.shareTask)

                    presentation.isLocked = true
                    anchorView.isLocked = true
                    #expect(window.isHidden)
                    await shareTask.value
                    #expect(exportScreen.presentedViewController == nil)
                }

                try await TestSupport.waitUntil({ weakExportController == nil }, "The export screen outlived the lock", timeout: .seconds(5))
                let exports = (try? FileManager.default.contentsOfDirectory(atPath: CardExportFiles.rootDirectory.path)) ?? []
                #expect(exports.isEmpty)
            }
        }

        /// A lock that lands while a card's page is popped, applied to the anchor at once so it
        /// lands within the pop.
        @Test("A lock while a card's page is popped takes the window down at once")
        func lockWhilePagePops() async throws {
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, lockScreenWindow in
                let (anchorView, window) = try Self.putUp(in: hostingController)
                defer { window.remove() }
                let stackViewController = try await Self.loadedStack(in: window)
                _ = try await Self.pushCardPage(over: stackViewController)
                let navigationController = try #require(stackViewController.navigationController)
                navigationController.popViewController(animated: true)
                try #require(navigationController.viewControllers.count == 1)
                try #require(navigationController.transitionCoordinator != nil)
                #expect(window.isShowingMoreThanWallet)

                presentation.isLocked = true
                anchorView.isLocked = true
                #expect(window.isHidden && window.rootViewController == nil)
                #expect(lockScreenWindow.isKeyWindow)
            }
        }

        /// The window rises above the lock screen once the unlock animation is over. A lock before
        /// then keeps it below, and an unlock before the window is taken down raises it again.
        /// On the suite's immediate clock the raise can land before SwiftUI's next update, so the
        /// first lock is applied to the anchor at once.
        @Test("The unlocked window rises after the unlock animation, and a lock keeps it below")
        func windowLevels() async throws {
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, lockScreenWindow in
                let (anchorView, window) = try Self.putUp(in: hostingController)
                defer { window.remove() }
                #expect(window.windowLevel < lockScreenWindow.windowLevel)
                let firstRaise = try #require(window.raiseTask)

                presentation.isLocked = true
                anchorView.isLocked = true
                #expect(window.isLocked)
                #expect(firstRaise.isCancelled)
                await firstRaise.value
                #expect(window.windowLevel < lockScreenWindow.windowLevel)
                #expect(lockScreenWindow.isKeyWindow)

                presentation.isLocked = false
                try await TestSupport.waitUntil({ !window.isLocked }, "The unlock did not reach the window", timeout: .seconds(1))
                #expect(window.isKeyWindow && window.rootViewController != nil)
                let secondRaise = try #require(window.raiseTask)
                await secondRaise.value
                #expect(window.windowLevel > lockScreenWindow.windowLevel)

                presentation.isLocked = true
                try await TestSupport.waitUntil({ window.isLocked }, "The second lock did not reach the window", timeout: .seconds(1))
                #expect(window.windowLevel < lockScreenWindow.windowLevel)
                presentation.isPresented = false
                try await TestSupport.waitUntil({ window.isHidden }, "The removal did not take the window down", timeout: .seconds(1))
            }
        }

        @Test("A scan is presented only over a screen in a window that is shown")
        func scanNeedsAShownWindow() async throws {
            let viewController = UIViewController()
            #expect(!viewController.isInShownWindow && !viewController.canPresentScan)
            try await TestSupport.shown(viewController) { viewController, window in
                #expect(viewController.isInShownWindow && viewController.canPresentScan)

                let presented = UIViewController()
                viewController.present(presented, animated: false)
                try await Self.waitUntilPresented(presented)
                #expect(viewController.isInShownWindow && !viewController.canPresentScan)
                viewController.dismiss(animated: false)
                try await TestSupport.waitUntil({ viewController.presentedViewController == nil }, "The presented screen was not dismissed")

                window.isHidden = true
                #expect(!viewController.isInShownWindow && !viewController.canPresentScan)
            }
        }

        /// Edit card's photo picker hands its photo over after the window is hidden, as a lock
        /// hides it before letting go of it. The lock then takes Edit card down with the wallet.
        @Test("A photo handed over to Edit card in a hidden window presents nothing")
        func editCardHandOverInHiddenWindow() async throws {
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, _ in
                let (_, window) = try Self.putUp(in: hostingController)
                defer { window.remove() }
                let wallet = NSHashTable<AnyObject>.weakObjects()
                weak var weakEditController: CardEditNavigationController?
                do {
                    let stackViewController = try await Self.loadedStack(in: window)
                    let editController = try #require(CardEditNavigationController(
                        walletCard: TestSupport.northwindCard,
                        recognizedTexts: TestSupport.paymentRecognizedTexts
                    ))
                    stackViewController.present(editController, animated: false)
                    try await Self.waitUntilPresented(editController)
                    let detailsViewController = editController.detailsViewController
                    detailsViewController.didRequestPhoto(detailsViewController, .front, .photoLibrary)
                    try await TestSupport.waitUntil(
                        { editController.presentedViewController is PHPickerViewController },
                        "Edit card did not open the photo picker"
                    )
                    editController.dismiss(animated: false)
                    try await TestSupport.waitUntil({ editController.presentedViewController == nil }, "The photo picker was not dismissed")
                    weakEditController = editController
                    wallet.add(stackViewController)

                    window.isHidden = true
                    editController.startPicker.didPick(editController.startPicker, .photo(TestSupport.cardPhoto))

                    #expect(editController.presentedViewController == nil)
                    presentation.isPresented = false
                }

                try await TestSupport.waitUntil({ weakEditController == nil && wallet.allObjects.isEmpty }, "Edit card outlived the lock", timeout: .seconds(5))
            }
        }

        /// The scan flow's own pickers hand over after the window is hidden too, and the flow
        /// puts no screen in it.
        @Test(
            "A photo or file handed over to the scan flow in a hidden window changes nothing",
            arguments: [ScanPhotoSource.photoLibrary, .files]
        )
        func scanFlowHandOverInHiddenWindow(source: ScanPhotoSource) async throws {
            let photoData = try #require(TestSupport.cardPhoto.pngData())
            let pages = try #require(ScanFilePages(data: photoData))
            let flowController = CardScanFlowController(
                cardType: .payment,
                start: source == .files ? .filePages(pages) : .photo(TestSupport.cardPhoto),
                detectedRectangles: [],
                recognizedTexts: []
            )
            try await TestSupport.shown(flowController) { flowController, window in
                let cropViewController = try #require(flowController.topViewController as? ScanCropViewController)
                cropViewController.didTapSecondaryAction(cropViewController)
                try await TestSupport.waitUntil({ flowController.presentedViewController != nil }, "The scan flow did not open its picker")
                flowController.dismiss(animated: false)
                try await TestSupport.waitUntil({ flowController.presentedViewController == nil }, "The picker was not dismissed")

                window.isHidden = true
                if source == .files {
                    flowController.filePicker.didPickPages(flowController.filePicker, pages)
                } else {
                    flowController.photoPicker.didPickImage(flowController.photoPicker, TestSupport.cardPhoto)
                }

                #expect(flowController.viewControllers == [cropViewController])
            }
        }

        /// The add-card sheet's own photo picker hands its photo over after the window is hidden,
        /// as a lock hides it before letting go of it.
        @Test("A photo handed over to the add-card sheet in a hidden window presents nothing")
        func addCardHandOverInHiddenWindow() async throws {
            let presentation = Presentation()
            try await TestSupport.shown(UIHostingController(rootView: Host(presentation: presentation))) { hostingController, _ in
                let (_, window) = try Self.putUp(in: hostingController)
                defer { window.remove() }
                let stackViewController = try await Self.loadedStack(in: window)
                let addCardController = AddCardNavigationController()
                stackViewController.present(addCardController, animated: false)
                try await Self.waitUntilPresented(addCardController)
                let methodViewController = AddCardMethodViewController(type: .payment)
                addCardController.pushViewController(methodViewController, animated: false)
                try await TestSupport.waitUntil({ methodViewController.viewIfLoaded?.window != nil }, "The method screen was not pushed")

                window.isHidden = true
                methodViewController.photoPicker.didPickImage(methodViewController.photoPicker, TestSupport.cardPhoto)

                #expect(methodViewController.presentedViewController == nil)
            }
        }

        /// Lays the host out the way SwiftUI would in a window, so the anchor puts the unlocked
        /// window up, and the stack in it is made within the test's dependencies.
        private static func putUp(
            in hostingController: UIHostingController<Host>
        ) throws -> (UnlockedWindowPresenter.AnchorView, UnlockedWindow) {
            hostingController.view.layoutIfNeeded()
            let anchorView = try #require(hostingController.view.descendants(of: UnlockedWindowPresenter.AnchorView.self).first)
            let window = try #require(anchorView.unlockedWindow)
            window.rootViewController?.view.layoutIfNeeded()
            return (anchorView, window)
        }

        /// The stack in the unlocked window, once it has loaded the seeded card.
        private static func loadedStack(in window: UnlockedWindow) async throws -> WalletCardStackUIViewController {
            let rootViewController = try #require(window.rootViewController)
            rootViewController.view.layoutIfNeeded()
            let stackView = try #require(rootViewController.view.descendants(of: WalletCardStackUIView.self).first)
            let stackViewController = try #require(stackView.next as? WalletCardStackUIViewController)
            try await TestSupport.waitUntil({ stackView.items.count == 1 }, "The stack did not load the seeded card")
            stackView.layoutIfNeeded()
            return stackViewController
        }

        /// Puts `shown` up the way the wallet does and returns what it consists of.
        private static func show(
            _ shown: Shown,
            over stackViewController: WalletCardStackUIViewController
        ) async throws -> [AnyObject] {
            switch shown {
            case .nothing:
                return []
            case .fullScreenFromStack:
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let item = try #require(stackView.items.first)
                stackView.selectedCardDidRequestFullScreen(stackView, item, false, nil)
                return try await presentedChain(over: stackViewController)
            case .deleteConfirmationFromStack:
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let item = try #require(stackView.items.first)
                stackViewController.confirmDelete(item.walletCard.card, animated: false)
                return try await presentedChain(over: stackViewController)
            case .cardPage:
                let page = try await pushCardPage(over: stackViewController)
                return [page, page.view]
            case .fullScreenFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                page.didRequestFullScreen(page, page.item, false, nil)
                return [page, page.view] + (try await presentedChain(over: page))
            case .deleteConfirmationFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                stackViewController.confirmDelete(page.item.walletCard.card, animated: false)
                return [page, page.view] + (try await presentedChain(over: page))
            case .exportWithShareSheet:
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let item = try #require(stackView.items.first)
                stackViewController.export(item, animated: false)
                try await openShareSheet(in: stackViewController)
                return try await presentedChain(over: stackViewController)
            case .exportWithShareSheetFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                stackViewController.export(page.item, animated: false)
                try await openShareSheet(in: page)
                return [page, page.view] + (try await presentedChain(over: page))
            case .editSheetWithScanFlowFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                let editController = try #require(CardEditNavigationController(
                    walletCard: TestSupport.northwindCard,
                    recognizedTexts: TestSupport.paymentRecognizedTexts
                ))
                page.present(editController, animated: false)
                try await waitUntilPresented(editController)
                editController.present(CardScanFlowController(
                    cardType: .payment,
                    start: .photo(TestSupport.cardPhoto),
                    singleSide: .front,
                    detectedRectangles: []
                ), animated: false)
                return [page, page.view] + (try await presentedChain(over: page))
            case .newPageScanFlowFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                page.present(CardScanFlowController(
                    cardType: .passport,
                    start: .photo(TestSupport.cardPhoto),
                    singleExtraPage: CardScanFlowController.SingleExtraPage(id: "new-visa", kind: .visa, title: "Visa"),
                    finishTitle: "Save",
                    detectedRectangles: [],
                    recognizedTexts: []
                ), animated: false)
                return [page, page.view] + (try await presentedChain(over: page))
            case .editSheetTyping:
                let editController = try #require(CardEditNavigationController(
                    walletCard: TestSupport.northwindCard,
                    recognizedTexts: TestSupport.paymentRecognizedTexts
                ))
                stackViewController.present(editController, animated: false)
                try await waitUntilPresented(editController)
                let newFieldController = UINavigationController(
                    rootViewController: CardDetailsNewFieldViewController(draft: CardDetailsNewFieldDraft())
                )
                // Animated, as the app presents it: the title takes the keyboard during the transition.
                editController.present(newFieldController, animated: true)
                try await TestSupport.waitUntil(
                    { newFieldController.view.descendants(of: UITextField.self).contains(where: \.isFirstResponder) },
                    "The new field's title did not start editing"
                )
                return try await presentedChain(over: stackViewController)
                    + newFieldController.view.descendants(of: UITextField.self)
            case .addCardSheet:
                stackViewController.present(AddCardNavigationController(), animated: false)
                return try await presentedChain(over: stackViewController)
            case .camera:
                let addCardController = AddCardNavigationController()
                stackViewController.present(addCardController, animated: false)
                try await waitUntilPresented(addCardController)
                addCardController.present(CardScanFlowController(
                    cardType: .payment,
                    start: .camera,
                    cameraPreview: ScanCameraViewController.Preview(image: TestSupport.cardPhoto)
                ), animated: false)
                return try await presentedChain(over: stackViewController)
            case .photoPicker:
                let addCardController = AddCardNavigationController()
                stackViewController.present(addCardController, animated: false)
                try await waitUntilPresented(addCardController)
                addCardController.present(PHPickerViewController(configuration: PHPickerConfiguration()), animated: false)
                return try await presentedChain(over: stackViewController)
            case .photoPickerFromStack:
                stackViewController.present(PHPickerViewController(configuration: PHPickerConfiguration()), animated: false)
                return try await presentedChain(over: stackViewController)
            case .documentPickerFromStack:
                stackViewController.present(
                    UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: false),
                    animated: false
                )
                return try await presentedChain(over: stackViewController)
            case .photoPickerFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                page.present(PHPickerViewController(configuration: PHPickerConfiguration()), animated: false)
                return [page, page.view] + (try await presentedChain(over: page))
            case .documentPickerFromCardPage:
                let page = try await pushCardPage(over: stackViewController)
                page.present(
                    UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: false),
                    animated: false
                )
                return [page, page.view] + (try await presentedChain(over: page))
            case .documentPicker:
                let addCardController = AddCardNavigationController()
                stackViewController.present(addCardController, animated: false)
                try await waitUntilPresented(addCardController)
                addCardController.present(
                    UIDocumentPickerViewController(forOpeningContentTypes: [.pdf, .image], asCopy: false),
                    animated: false
                )
                return try await presentedChain(over: stackViewController)
            case .manualEntry, .manualEntryColourPicker:
                let addCardController = AddCardNavigationController()
                stackViewController.present(addCardController, animated: false)
                try await waitUntilPresented(addCardController)
                let manualEntryViewController = ManualPaymentCardViewController(draft: ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", securityCode: "123"))
                addCardController.pushViewController(manualEntryViewController, animated: false)
                try await TestSupport.waitUntil({ manualEntryViewController.viewIfLoaded?.window != nil }, "Manual entry was not pushed")
                if shown == .manualEntryColourPicker {
                    manualEntryViewController.pickCustomColor(animated: false)
                }
                return try await presentedChain(over: stackViewController)
            case .editTypedCard:
                @Dependency(\.defaultDatabase) var database
                try ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", securityCode: "123").save(in: database)
                let typedCard = try #require(try await database.read { db in try ReadableWalletCards().fetch(db) }.first { $0.frontImage == nil })
                let editController = try #require(ManualPaymentCardEditNavigationController(walletCard: typedCard))
                stackViewController.present(editController, animated: false)
                return try await presentedChain(over: stackViewController)
            case .settings:
                stackViewController.presentSettings(animated: false)
                return try await presentedChain(over: stackViewController)
            case .settingsPage:
                stackViewController.presentSettings(animated: false)
                let settingsController = try #require(
                    try await presentedChain(over: stackViewController).first as? SettingsNavigationController
                )
                settingsController.settingsViewController.open(.autoLock, animated: false)
                let page = try #require(settingsController.topViewController)
                try await TestSupport.waitUntil({ page.viewIfLoaded?.window != nil }, "The Settings page was not pushed")
                return try await presentedChain(over: stackViewController)
            }
        }

        /// A card's page pushed over the unlocked wallet, as Grid opens it.
        private static func pushCardPage(
            over stackViewController: WalletCardStackUIViewController
        ) async throws -> WalletCardPageViewController {
            let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
            let item = try #require(stackView.items.first)
            stackViewController.openPage(for: item, animated: false)
            let page = try #require(stackViewController.navigationController?.topViewController as? WalletCardPageViewController)
            try await TestSupport.waitUntil({ page.viewIfLoaded?.window != nil }, "The card page was not pushed")
            return page
        }

        /// Everything presented above `viewController`'s window root, and the views of it, once
        /// presenting has finished. UIKit picks the presenter, so this starts from the root.
        private static func presentedChain(over viewController: UIViewController) async throws -> [AnyObject] {
            let rootViewController = try #require(viewController.view.window?.rootViewController)
            try await TestSupport.waitUntil({ rootViewController.presentedViewController != nil }, "Nothing was presented")
            var chain: [AnyObject] = []
            var presented = rootViewController.presentedViewController
            while let viewController = presented {
                try await waitUntilPresented(viewController)
                for controller in [viewController] + ((viewController as? UINavigationController)?.viewControllers ?? []) {
                    chain.append(controller)
                    if let view = controller.viewIfLoaded {
                        chain.append(view)
                    }
                }
                presented = viewController.presentedViewController
            }
            return chain
        }

        /// Share on the export screen presented over `viewController`'s window root, as a tap does:
        /// it writes the files, then opens the share sheet.
        private static func openShareSheet(in viewController: UIViewController) async throws {
            let rootViewController = try #require(viewController.view.window?.rootViewController)
            let exportController = try #require(rootViewController.presentedViewController as? CardExportNavigationController)
            try await waitUntilPresented(exportController)
            exportController.exportViewController.share(animated: false)
            try await TestSupport.waitUntil(
                { exportController.exportViewController.presentedViewController is UIActivityViewController },
                "Share did not open the share sheet"
            )
        }

        /// Presenting finishes on a later turn of the run loop, even without animation.
        private static func waitUntilPresented(_ viewController: UIViewController) async throws {
            try await TestSupport.waitUntil(
                { viewController.viewIfLoaded?.window != nil && !viewController.isBeingPresented },
                "\(type(of: viewController)) was not presented"
            )
        }
    }
}

/// Wakes from `sleep` at once. `ImmediateClock` does too, but only after yielding 20 times to
/// background-priority tasks, which the simulator held back for seconds.
private struct NonYieldingImmediateClock: Clock {
    var now: ContinuousClock.Instant { .now }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
        try Task.checkCancellation()
    }
}
