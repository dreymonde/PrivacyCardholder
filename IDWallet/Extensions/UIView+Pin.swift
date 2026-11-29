//
//  UIView+Pin.swift
//  IDWallet
//
//  Created by Oleg on 5/4/26.
//

import UIKit

extension UILayoutHolder {

    func pin(padding: CGFloat) {
        pin(insets: .init(top: padding, leading: padding, bottom: padding, trailing: padding))
    }

    func pin(insets: NSDirectionalEdgeInsets = .zero) {
        guard let superview else {
            assertionFailure("cannot pin without superview; make sure you're calling addSubview first")
            return
        }
        pin(to: superview, insets: insets)
    }
    
    func pin(to item: UILayoutItem, insets: NSDirectionalEdgeInsets = .zero) {
        translatesAutoresizingMaskIntoConstraints = false
        activate([
            leadingAnchor.constraint(equalTo: item.leadingAnchor, constant: insets.leading),
            topAnchor.constraint(equalTo: item.topAnchor, constant: insets.top),
            trailingAnchor.constraint(equalTo: item.trailingAnchor, constant: -insets.trailing),
            bottomAnchor.constraint(equalTo: item.bottomAnchor, constant: -insets.bottom),
        ])
    }
    
    func pin(toSuperviews keyPath: (UIView) -> UILayoutItem, insets: NSDirectionalEdgeInsets = .zero) {
        guard let superview else {
            return
        }
        pin(to: keyPath(superview), insets: insets)
    }
    
    // This function is for pinning same type of anchors,
    // for example, leading to leading or bottom to bottom.
    // Thus, "inset" will correctly "flip" the constant to make
    // it an actual inset
    @discardableResult
    func pin<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        to otherLayoutItem: UILayoutItem? = nil,
        inset: CGFloat = 0
    ) -> NSLayoutConstraint where Anchor: NSLayoutAnchor<Axis> {
        let anchor = self[keyPath: edge]
        switch anchor {
        case self.trailingAnchor, self.bottomAnchor, self.rightAnchor:
            // The bottom, right, and trailing insets (and relations, if an inequality) are inverted to become offsets
            return constraint(edge, constant: -inset, to: otherLayoutItem, sizingOption: .equal)
        default:
            return constraint(edge, constant: inset, to: otherLayoutItem, sizingOption: .equal)
        }
    }
    
    // This function is for pinning same type of anchors,
    // for example, leading to leading or bottom to bottom.
    // Thus, "inset" will correctly "flip" the constant to make
    // it an actual inset
    @discardableResult
    func pin<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        toSuperviews keyPath: (UIView) -> UILayoutItem,
        inset: CGFloat = 0
    ) -> NSLayoutConstraint? where Anchor: NSLayoutAnchor<Axis> {
        guard let superview else {
            return nil
        }
        return pin(edge, to: keyPath(superview), inset: inset)
    }
    
    // This function is for pinning to arbitraty anchors.
    // Since you can pin leading to trailing and so on,
    // pass "constant" directly to auto layout instead of "inset"
    @discardableResult
    func pin<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        to otherAnchor: Anchor,
        constant: CGFloat = 0
    ) -> NSLayoutConstraint where Anchor: NSLayoutAnchor<Axis> {
        constraint(edge, constant: constant, to: otherAnchor, sizingOption: .equal)
    }
    
    @available(*, unavailable, message: "if you're trying to pin an anchor to a different anchor (for example, trailing to leading), you cannot use `inset`. instead, use `constant`", renamed: "pin(_:to:constant:)")
    @discardableResult
    func pin<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        to otherAnchor: Anchor,
        inset: CGFloat
    ) -> NSLayoutConstraint where Anchor: NSLayoutAnchor<Axis> {
        pin(edge, to: otherAnchor, constant: inset)
    }
        
    /// Creates "less than or equal" relationship to its superview or specified container, meaning the view will not grow past the size of its container
    @discardableResult
    func limit<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        to otherLayoutItem: UILayoutItem? = nil,
        inset constant: CGFloat = 0
    ) -> NSLayoutConstraint where Anchor: NSLayoutAnchor<Axis> {
        let anchor = self[keyPath: edge]
        switch anchor {
        case self.trailingAnchor, self.bottomAnchor, self.rightAnchor:
            // The bottom, right, and trailing insets (and relations, if an inequality) are inverted to become offsets
            return constraint(edge, constant: -constant, to: otherLayoutItem, sizingOption: .lessThanOrEqual)
        default:
            return constraint(edge, constant: constant, to: otherLayoutItem, sizingOption: .greaterThanOrEqual)
        }
    }
    
    /// Creates "less than or equal" relationship to its superview or specified container, meaning the view will not grow past the size of its container
    @discardableResult
    func limit<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        toSuperviews keyPath: (UIView) -> UILayoutItem,
        inset: CGFloat = 0
    ) -> NSLayoutConstraint? where Anchor: NSLayoutAnchor<Axis> {
        guard let superview else {
            return nil
        }
        return limit(edge, to: keyPath(superview), inset: inset)
    }
    
    @discardableResult
    func pin(
        _ dimension: KeyPath<UILayoutItem, NSLayoutDimension>,
        multiplier: CGFloat = 1.0,
        to otherLayoutItem: UILayoutItem? = nil
    ) -> NSLayoutConstraint {
        let otherLayoutItem = otherLayoutItem ?? superview
        guard let otherLayoutItem else {
            assertionFailure("cannot pin without superview; make sure you're calling addSubview first")
            return NSLayoutConstraint()
        }
        return pin(dimension, multiplier: multiplier, to: otherLayoutItem[keyPath: dimension])
    }
    
    @discardableResult
    func pin(
        _ dimension: KeyPath<UILayoutItem, NSLayoutDimension>,
        multiplier: CGFloat = 1.0,
        to otherDimension: NSLayoutDimension
    ) -> NSLayoutConstraint {
        translatesAutoresizingMaskIntoConstraints = false
        let constraint = self[keyPath: dimension].constraint(equalTo: otherDimension, multiplier: multiplier)
        activate([constraint])
        return constraint
    }
    
    @discardableResult
    func set(
        _ dimension: KeyPath<UILayoutItem, NSLayoutDimension>,
        equalTo: CGFloat
    ) -> NSLayoutConstraint {
        translatesAutoresizingMaskIntoConstraints = false
        let constraint = self[keyPath: dimension].constraint(equalToConstant: equalTo)
        activate([constraint])
        return constraint
    }
    
    @discardableResult
    func set(
        _ dimension: KeyPath<UILayoutItem, NSLayoutDimension>,
        lessThanOrEqualTo constant: CGFloat
    ) -> NSLayoutConstraint {
        translatesAutoresizingMaskIntoConstraints = false
        let constraint = self[keyPath: dimension].constraint(lessThanOrEqualToConstant: constant)
        activate([constraint])
        return constraint
    }
    
    @discardableResult
    func set(
        _ dimension: KeyPath<UILayoutItem, NSLayoutDimension>,
        greaterThanOrEqualTo constant: CGFloat
    ) -> NSLayoutConstraint {
        translatesAutoresizingMaskIntoConstraints = false
        let constraint = self[keyPath: dimension].constraint(greaterThanOrEqualToConstant: constant)
        activate([constraint])
        return constraint
    }

    /// At least as large as another dimension, plus `constant`.
    @discardableResult
    func set(
        _ dimension: KeyPath<UILayoutItem, NSLayoutDimension>,
        greaterThanOrEqualTo otherDimension: NSLayoutDimension,
        constant: CGFloat = 0
    ) -> NSLayoutConstraint {
        translatesAutoresizingMaskIntoConstraints = false
        let constraint = self[keyPath: dimension].constraint(greaterThanOrEqualTo: otherDimension, constant: constant)
        activate([constraint])
        return constraint
    }
}

extension NSLayoutConstraint {
    @discardableResult
    func withPriority(_ priority: UILayoutPriority) -> NSLayoutConstraint {
        self.priority = priority
        return self
    }
}

extension UILayoutHolder {
    private func constraint<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        constant: CGFloat,
        to otherLayoutItem: UILayoutItem?,
        sizingOption: ConstraintSizingOption
    ) -> NSLayoutConstraint where Anchor: NSLayoutAnchor<Axis> {
        let otherLayoutItem = otherLayoutItem ?? superview
        guard let otherLayoutItem else {
            assertionFailure("cannot pin without superview; make sure you're calling addSubview first")
            return NSLayoutConstraint()
        }
        translatesAutoresizingMaskIntoConstraints = false
        let constraint: NSLayoutConstraint
        switch sizingOption {
        case .equal:
            constraint = self[keyPath: edge].constraint(equalTo: otherLayoutItem[keyPath: edge], constant: constant)
        case .greaterThanOrEqual:
            constraint = self[keyPath: edge].constraint(greaterThanOrEqualTo: otherLayoutItem[keyPath: edge], constant: constant)
        case .lessThanOrEqual:
            constraint = self[keyPath: edge].constraint(lessThanOrEqualTo: otherLayoutItem[keyPath: edge], constant: constant)
        }
        activate([constraint])
        return constraint
    }
    
    private func constraint<Anchor, Axis>(
        _ edge: KeyPath<UILayoutItem, Anchor>,
        constant: CGFloat,
        to otherAnchor: Anchor,
        sizingOption: ConstraintSizingOption
    ) -> NSLayoutConstraint where Anchor: NSLayoutAnchor<Axis> {
        translatesAutoresizingMaskIntoConstraints = false
        let constraint: NSLayoutConstraint
        switch sizingOption {
        case .equal:
            constraint = self[keyPath: edge].constraint(equalTo: otherAnchor, constant: constant)
        case .greaterThanOrEqual:
            constraint = self[keyPath: edge].constraint(greaterThanOrEqualTo: otherAnchor, constant: constant)
        case .lessThanOrEqual:
            constraint = self[keyPath: edge].constraint(lessThanOrEqualTo: otherAnchor, constant: constant)
        }
        activate([constraint])
        return constraint
    }
}

extension UIView {
    /// Tip: use `variateConstraints(forHorizontalSizeClass: .regular)` to create iPad-specific layouts
    func variateConstraints(
        forHorizontalSizeClass hSizeClass: UIUserInterfaceSizeClass,
        _ perform: (SizeClassSpecificLayout) -> Void,
        `else` elsePerform: (SizeClassSpecificLayout) -> Void = { _ in }
    ) {
        let layout = SizeClassSpecificLayout(self, horizontalSize: hSizeClass, verticalSize: .unspecified)
        perform(layout)
        if let opposite = hSizeClass.opposite {
            let elseLayout = SizeClassSpecificLayout(self, horizontalSize: opposite, verticalSize: .unspecified)
            elsePerform(elseLayout)
        }
        layout.activateConstraintsForCurrentSizeClass()
    }
    
    func variateConstraints(
        forVerticalSizeClass vSizeClass: UIUserInterfaceSizeClass,
        _ perform: (SizeClassSpecificLayout) -> Void,
        `else` elsePerform: (SizeClassSpecificLayout) -> Void = { _ in }
    ) {
        let layout = SizeClassSpecificLayout(self, horizontalSize: .unspecified, verticalSize: vSizeClass)
        perform(layout)
        if let opposite = vSizeClass.opposite {
            let elseLayout = SizeClassSpecificLayout(self, horizontalSize: .unspecified, verticalSize: opposite)
            elsePerform(elseLayout)
        }
    }
    
    func variateConstraints(
        forSizeClass sizeClass: (horizontal: UIUserInterfaceSizeClass, vertical: UIUserInterfaceSizeClass),
        _ perform: (SizeClassSpecificLayout) -> Void
    ) {
        let layout = SizeClassSpecificLayout(self, horizontalSize: sizeClass.horizontal, verticalSize: sizeClass.vertical)
        perform(layout)
    }
}

@MainActor
protocol UILayoutItem {
    var leadingAnchor: NSLayoutXAxisAnchor { get }
    var trailingAnchor: NSLayoutXAxisAnchor { get }
    var leftAnchor: NSLayoutXAxisAnchor { get }
    var rightAnchor: NSLayoutXAxisAnchor { get }
    var topAnchor: NSLayoutYAxisAnchor { get }
    var bottomAnchor: NSLayoutYAxisAnchor { get }
    var widthAnchor: NSLayoutDimension { get }
    var heightAnchor: NSLayoutDimension { get }
    var centerXAnchor: NSLayoutXAxisAnchor { get }
    var centerYAnchor: NSLayoutYAxisAnchor { get }
}

protocol UILayoutHolder: UILayoutItem, AnyObject {
    var superview: UIView? { get }
    var translatesAutoresizingMaskIntoConstraints: Bool { get set }
    func activate(_ constraints: [NSLayoutConstraint])
}

extension UIView: UILayoutItem, UILayoutHolder {
    func activate(_ constraints: [NSLayoutConstraint]) {
        NSLayoutConstraint.activate(constraints)
    }
}
extension UILayoutGuide: UILayoutItem { }

fileprivate enum ConstraintSizingOption {
    case equal
    case greaterThanOrEqual
    case lessThanOrEqual
}

// MARK: - SizeClassSpecificLayout

final class SizeClassSpecificLayout {
    fileprivate let view: UIView
    let sizeClass: SizeClass?

    init(view: UIView, sizeClass: SizeClass?) {
        self.view = view
        self.sizeClass = sizeClass
    }
    
    internal init(_ view: UIView,
                  horizontalSize: UIUserInterfaceSizeClass,
                  verticalSize: UIUserInterfaceSizeClass) {
        self.view = view
        self.sizeClass = SizeClass(horizontal: horizontalSize, vertical: verticalSize)
    }
    
    fileprivate func activateConstraintsForCurrentSizeClass() {
        _SizeClassLayoutHelperView.resolve(for: view)
            .switchSizeClass(from: nil, to: SizeClass(horizontal: view.traitCollection.horizontalSizeClass, vertical: view.traitCollection.verticalSizeClass))
    }
}

extension SizeClassSpecificLayout: UILayoutItem {
    var leadingAnchor: NSLayoutXAxisAnchor {
        view.leadingAnchor
    }
    var trailingAnchor: NSLayoutXAxisAnchor {
        view.trailingAnchor
    }
    var leftAnchor: NSLayoutXAxisAnchor {
        view.leftAnchor
    }
    var rightAnchor: NSLayoutXAxisAnchor {
        view.rightAnchor
    }
    var topAnchor: NSLayoutYAxisAnchor {
        view.topAnchor
    }
    var bottomAnchor: NSLayoutYAxisAnchor {
        view.bottomAnchor
    }
    var widthAnchor: NSLayoutDimension {
        view.widthAnchor
    }
    var heightAnchor: NSLayoutDimension {
        view.heightAnchor
    }
    var centerXAnchor: NSLayoutXAxisAnchor {
        view.centerXAnchor
    }
    var centerYAnchor: NSLayoutYAxisAnchor {
        view.centerYAnchor
    }
}

extension SizeClassSpecificLayout: UILayoutHolder {
    var superview: UIView? {
        view.superview
    }
    var translatesAutoresizingMaskIntoConstraints: Bool {
        get {
            view.translatesAutoresizingMaskIntoConstraints
        }
        set {
            view.translatesAutoresizingMaskIntoConstraints = newValue
        }
    }
    
    func activate(_ constraints: [NSLayoutConstraint]) {
        if let sizeClass {
            _SizeClassLayoutHelperView.resolve(for: view)
                .add(constraints, sizeClass: sizeClass)
        } else {
            _SizeClassLayoutHelperView.resolve(for: view)
                .activate(constraints)
        }
    }
}

final class _SizeClassLayoutHelperView: UIView {
    private var sizedConstraints = [SizeClass: [NSLayoutConstraint]]()
    
    internal static func resolve(for view: UIView) -> _SizeClassLayoutHelperView {
        for child in view.subviews {
            if let layoutView = child as? _SizeClassLayoutHelperView {
                return layoutView
            }
        }
        let layoutView = _SizeClassLayoutHelperView()
        view.addSubview(layoutView)
        return layoutView
    }
    
    internal func add(_ constraints: [NSLayoutConstraint], sizeClass: SizeClass) {
        sizedConstraints[sizeClass, default: []] += constraints
    }
    
    private func sizedConstraints(_ sizeClass: SizeClass) -> [NSLayoutConstraint] {
        return sizedConstraints[sizeClass, default: []]
    }
    
    internal func switchSizeClass(from fromSizeClass: SizeClass?, to toSizeClass: SizeClass?) {
        guard fromSizeClass != toSizeClass else { return }
        let activate = toSizeClass?.matches() ?? []
        if let old = fromSizeClass {
            let deactivate = old.matches().subtracting(activate)
            for sizeClass in deactivate {
                sizedConstraints(sizeClass).forEach { $0.isActive = false }
            }
        }
        for sizeClass in activate {
            sizedConstraints(sizeClass).forEach { $0.isActive = true }
        }
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        let newSizeClass = SizeClass(horizontal: traitCollection.horizontalSizeClass,
                                     vertical: traitCollection.verticalSizeClass)
        let oldSizeClass = SizeClass(horizontal: previousTraitCollection?.horizontalSizeClass,
                                     vertical: previousTraitCollection?.verticalSizeClass)
        switchSizeClass(from: oldSizeClass, to: newSizeClass)
    }
}

/// Internal representation of the combination of horizontal and vertical UIUserInterfaceSizeClass values
internal enum SizeClass {
    
    case hcompact, hregular
    case hcompact_vcompact, hcompact_vregular
    case hregular_vcompact, hregular_vregular
    case vcompact, vregular
    
    init?(horizontal: UIUserInterfaceSizeClass?, vertical: UIUserInterfaceSizeClass?) {
        switch (horizontal, vertical) {
        case (.compact?, .compact?): self = .hcompact_vcompact
        case (.compact?, .regular?): self = .hcompact_vregular
        case (.regular?, .compact?): self = .hregular_vcompact
        case (.regular?, .regular?): self = .hregular_vregular
        case (.compact?, _): self = .hcompact
        case (.regular?, _): self = .hregular
        case (_, .compact?): self = .vcompact
        case (_, .regular?): self = .vregular
        default: return nil
        }
    }
    
    /// Retrieve the set of SizeClass values, that *this SizeClass.
    /// E.g., a constraint that is active for `.hcompact_vcompact`, is also active for `.hcompact` or `.vcompact`.
    func matches() -> Set<SizeClass> {
        switch self {
        case .hcompact_vcompact: return [.hcompact_vcompact, .hcompact, .vcompact]
        case .hcompact_vregular: return [.hcompact_vregular, .hcompact, .vregular]
        case .hregular_vcompact: return [.hregular_vcompact, .hregular, .vcompact]
        case .hregular_vregular: return [.hregular_vregular, .hregular, .vregular]
        case .hcompact, .hregular, .vcompact, .vregular: return [self]
        }
    }
}

extension UIUserInterfaceSizeClass {
    var opposite: UIUserInterfaceSizeClass? {
        switch self {
        case .unspecified:
            return nil
        case .compact:
            return .regular
        case .regular:
            return .compact
        @unknown default:
            return nil
        }
    }
}
