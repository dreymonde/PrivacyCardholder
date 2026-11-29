//
//  WalletCardPagePager.swift
//  IDWallet
//

import Delegated
import UIKit

/// Swipes an opened passport through its pages. The first page is the card itself, which the pager
/// moves aside; every other page shows on a panel the photo page's size beside it, so the tray
/// below keeps its place. The next page's edge shows beside the screen's edge.
final class WalletCardPagePager: NSObject, UIScrollViewDelegate {
    @Delegated var didShowPage: (WalletCardPagePager, _ index: Int) -> Void

    static let pageSpacing: CGFloat = 12

    private let scrollView = PagerScrollView()
    private weak var cardView: UIView?
    private var panels: [WalletCardPagePanelView] = []
    private(set) var shownPageIndex = 0

    /// `host` takes the swipe; `cardView` is the card, the first page, which sits in `host`.
    init(host: UIView, cardView: UIView) {
        self.cardView = cardView
        super.init()
        scrollView.isPagingEnabled = true
        scrollView.clipsToBounds = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = false
        scrollView.isUserInteractionEnabled = false
        scrollView.delegate = self
        host.insertSubview(scrollView, belowSubview: cardView)
        host.addGestureRecognizer(scrollView.panGestureRecognizer)
    }

    /// The pages after the card's own, as panels.
    var pageCount: Int {
        panels.count + 1
    }

    func configure(extraPages: [UIImage?], aspectRatios: [CGFloat]) {
        while panels.count > extraPages.count {
            panels.removeLast().removeFromSuperview()
        }
        while panels.count < extraPages.count {
            let panel = WalletCardPagePanelView()
            scrollView.addSubview(panel)
            panels.append(panel)
        }
        for (index, panel) in panels.enumerated() {
            panel.configure(image: extraPages[index], aspectRatio: aspectRatios[index])
        }
        layoutPanels()
        if shownPageIndex >= pageCount {
            showPage(at: pageCount - 1, animated: false)
        }
    }

    /// `pageFrame` is the card's frame in the host.
    func layout(pageFrame: CGRect) {
        let frame = CGRect(x: pageFrame.minX, y: pageFrame.minY, width: pageFrame.width + Self.pageSpacing, height: pageFrame.height)
        guard scrollView.frame != frame else {
            return
        }
        scrollView.frame = frame
        layoutPanels()
        scrollView.contentOffset.x = CGFloat(shownPageIndex) * frame.width
        moveCard()
    }

    func showPage(at index: Int, animated: Bool) {
        let index = min(max(index, 0), pageCount - 1)
        shownPageIndex = index
        scrollView.setContentOffset(CGPoint(x: CGFloat(index) * scrollView.bounds.width, y: 0), animated: animated)
        moveCard()
    }

    /// A picture of the page shown, when it is a page other than the card's own.
    func pictureOfShownPanel() -> UIView? {
        guard panels.indices.contains(shownPageIndex - 1) else {
            return nil
        }
        return panels[shownPageIndex - 1].snapshotView(afterScreenUpdates: false)
    }

    /// Takes the pager off the host and puts the card back.
    func remove() {
        scrollView.panGestureRecognizer.view?.removeGestureRecognizer(scrollView.panGestureRecognizer)
        scrollView.removeFromSuperview()
        cardView?.transform = .identity
    }

    private func layoutPanels() {
        let pageSize = CGSize(width: scrollView.bounds.width - Self.pageSpacing, height: scrollView.bounds.height)
        for (index, panel) in panels.enumerated() {
            panel.frame = CGRect(origin: CGPoint(x: CGFloat(index + 1) * scrollView.bounds.width, y: 0), size: pageSize)
        }
        scrollView.contentSize = CGSize(width: CGFloat(pageCount) * scrollView.bounds.width, height: scrollView.bounds.height)
    }

    private func moveCard() {
        cardView?.transform = CGAffineTransform(translationX: -scrollView.contentOffset.x, y: 0)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        moveCard()
        guard scrollView.bounds.width > 0, scrollView.isDragging || scrollView.isDecelerating else {
            return
        }
        let index = min(max(Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded()), 0), pageCount - 1)
        guard index != shownPageIndex else {
            return
        }
        shownPageIndex = index
        didShowPage(self, index)
    }
}

/// Takes only horizontal drags that start on the pages, so the tray's rows and the drag that
/// closes a card keep theirs.
private final class PagerScrollView: UIScrollView {
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === panGestureRecognizer else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        guard bounds.contains(panGestureRecognizer.location(in: self)) else {
            return false
        }
        // A touch that lands while the pages still move asks to begin at once, with no velocity
        // yet. Refused, the scroll view starts its deceleration over and pushes the page out again.
        guard !isDecelerating else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        let velocity = panGestureRecognizer.velocity(in: self)
        return abs(velocity.x) > abs(velocity.y) && super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    /// The card, the first page, is a control, and a scroll view leaves a drag that starts on a
    /// control to the control.
    override func touchesShouldCancel(in view: UIView) -> Bool {
        true
    }
}

/// A page other than the photo page, on a panel the photo page's size: a page of the panel's
/// proportions fills it, and any other shows whole and upright inside it.
final class WalletCardPagePanelView: UIView {
    private let imageView = UIImageView()
    private var aspectRatio: CGFloat = 1
    private static let cornerRadius = WalletCardStackConfiguration().cardCornerRadius
    private static let inset: CGFloat = 12

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = WalletCardDetailsTrayPalette.background
        layer.cornerRadius = Self.cornerRadius
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.20
        layer.shadowOffset = CGSize(width: 0, height: 8)
        layer.shadowRadius = 24
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = WalletCardPageStripPalette.placeholder
        addSubview(imageView)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func configure(image: UIImage?, aspectRatio: CGFloat) {
        imageView.image = image
        self.aspectRatio = aspectRatio
        setNeedsLayout()
    }

    private var fillsPanel: Bool {
        guard bounds.height > 0 else {
            return true
        }
        let panelAspectRatio = bounds.width / bounds.height
        return abs(aspectRatio - panelAspectRatio) / panelAspectRatio < 0.05
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: Self.cornerRadius).cgPath
        if fillsPanel {
            imageView.frame = bounds
            imageView.layer.cornerRadius = Self.cornerRadius
            return
        }
        let box = bounds.insetBy(dx: Self.inset, dy: Self.inset)
        let size = aspectRatio >= box.width / box.height
            ? CGSize(width: box.width, height: box.width / aspectRatio)
            : CGSize(width: box.height * aspectRatio, height: box.height)
        imageView.frame = CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height)
        imageView.layer.cornerRadius = 4
    }
}
