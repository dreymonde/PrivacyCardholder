//
//  ScanAddBackViewController.swift
//  IDWallet
//

import UIKit

/// After the front: the ways to add the back, led by the way the front came, or to go on
/// without it.
final class ScanAddBackViewController: UIViewController {
    @Delegated var didTapChoose: (ScanAddBackViewController) -> Void
    @Delegated var didTapScan: (ScanAddBackViewController) -> Void
    @Delegated var didTapSkip: (ScanAddBackViewController) -> Void

    private let frontImage: UIImage
    private let frontSource: ScanPhotoSource

    init(cardTypeName: String, frontImage: UIImage, frontSource: ScanPhotoSource) {
        self.frontImage = frontImage
        self.frontSource = frontSource
        super.init(nibName: nil, bundle: nil)
        title = cardTypeName
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        let frontImageView = ScanCardImageView()
        frontImageView.image = frontImage

        let scansFirst = frontSource == .camera
        let chooseButtonStyle: ScanButton.Style = scansFirst ? .lightSecondary : .lightPrimary
        let chooseButton = switch frontSource {
        case .files:
            ScanButton.make(title: "Choose from Files", systemName: "folder", style: chooseButtonStyle)
        case .camera, .photoLibrary:
            ScanButton.make(title: "Choose photo", systemName: "photo", style: chooseButtonStyle)
        }
        chooseButton.addTarget(self, action: #selector(chooseTapped), for: .touchUpInside)
        let scanButton = ScanButton.make(title: "Scan", systemName: "viewfinder", style: scansFirst ? .lightPrimary : .lightSecondary)
        scanButton.addTarget(self, action: #selector(scanTapped), for: .touchUpInside)
        let buttons = scansFirst ? [scanButton, chooseButton] : [chooseButton, scanButton]
        for button in buttons {
            button.contentHorizontalAlignment = .leading
            button.configuration?.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18)
            button.configuration?.imagePadding = 12
        }

        let skipButton = UIButton.underlinedText("Skip")
        skipButton.addTarget(self, action: #selector(skipTapped), for: .touchUpInside)

        let content = UIStackView(arrangedSubviews: [
            ScanSectionHeaderView(title: ScanSide.front.title, buttons: []),
            frontImageView,
            ScanSectionHeaderView(title: ScanSide.back.title, buttons: []),
            ScanMissingSideView(text: "No back photo"),
        ] + buttons + [
            skipButton,
        ])
        content.axis = .vertical
        content.spacing = 10
        content.setCustomSpacing(8, after: content.arrangedSubviews[0])
        content.setCustomSpacing(24, after: frontImageView)

        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 24, trailing: 16))
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
        scrollView.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        scrollView.pin(\.bottomAnchor)
    }

    @objc private func chooseTapped() {
        didTapChoose(self)
    }

    @objc private func scanTapped() {
        didTapScan(self)
    }

    @objc private func skipTapped() {
        didTapSkip(self)
    }
}
