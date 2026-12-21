#if os(iOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct MobileNativeFileTabSnapshot: Equatable, Identifiable {
    let id: UUID
    let title: String
    let isDirty: Bool
    let isRemote: Bool
    let isReadOnly: Bool
    /// Unsaved tabs can be renamed from their context menu (#1232).
    var canRename = false
}

struct MobileNativeFileTabBar: UIViewRepresentable {
    let tabs: [MobileNativeFileTabSnapshot]
    let selectedTabID: UUID?
    var isCollapsed = false
    /// Room kept free after New Tab for an accessory such as the inline toolbar.
    var trailingAccessoryWidth: CGFloat = 0
    let transitionColor: UIColor
    let transitionOpacity: CGFloat
    let onSelect: (UUID) -> Void
    let onClose: (UUID) -> Void
    let onMove: (UUID, UUID, Bool) -> Void
    let onAdd: () -> Void
    var onRename: ((UUID) -> Void)? = nil

    func makeUIView(context: Context) -> MobileNativeFileTabBarView {
        let view = MobileNativeFileTabBarView()
        configure(view)
        return view
    }

    func updateUIView(_ uiView: MobileNativeFileTabBarView, context: Context) {
        configure(uiView)
    }

    private func configure(_ view: MobileNativeFileTabBarView) {
        view.onSelect = onSelect
        view.onClose = onClose
        view.onMove = onMove
        view.onAdd = onAdd
        view.onRename = onRename
        view.setTrailingTransitionColor(transitionColor, opacity: transitionOpacity)
        view.isCollapsed = isCollapsed
        view.trailingAccessoryWidth = trailingAccessoryWidth
        view.apply(tabs: tabs, selectedTabID: selectedTabID)
    }
}

@MainActor
final class MobileNativeFileTabBarView: UIView, UIScrollViewDelegate {
    var onSelect: ((UUID) -> Void)?
    var onClose: ((UUID) -> Void)?
    var onMove: ((UUID, UUID, Bool) -> Void)?
    var onAdd: (() -> Void)?
    var onRename: ((UUID) -> Void)?

    private let scrollView = UIScrollView()
    private let tabsView = UIView()
    private let trailingTransitionView = UIView()
    private let trailingTransitionGradient = CAGradientLayer()
    private let addButton = MobileTabBarHitExpandingButton(type: .system)
    /// The 44 pt touch column the glass New Tab circle sits in.
    private var addButtonColumnFrame: CGRect = .zero
    private let separator = UIView()
    private var tabViewsByID: [UUID: MobileNativeFileTabItemView] = [:]
    private(set) var orderedTabIDs: [UUID] = []
    private(set) var selectedTabID: UUID?
    /// The slim iPad strip: smaller tabs, close buttons only on the current tab.
    var isCollapsed = false {
        didSet {
            guard isCollapsed != oldValue else { return }
            updateAddButtonConfiguration()
            setNeedsLayout()
        }
    }

    var trailingAccessoryWidth: CGFloat = 0 {
        didSet {
            guard trailingAccessoryWidth != oldValue else { return }
            setNeedsLayout()
        }
    }

    var managedTabViewCount: Int { tabViewsByID.count }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
        insetsLayoutMarginsFromSafeArea = true

        scrollView.backgroundColor = .clear
        scrollView.alwaysBounceHorizontal = false
        scrollView.alwaysBounceVertical = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.isDirectionalLockEnabled = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        scrollView.addSubview(tabsView)
        addSubview(scrollView)

        trailingTransitionView.isUserInteractionEnabled = false
        trailingTransitionView.isAccessibilityElement = false
        trailingTransitionView.isHidden = true
        trailingTransitionGradient.startPoint = CGPoint(x: 0, y: 0.5)
        trailingTransitionGradient.endPoint = CGPoint(x: 1, y: 0.5)
        trailingTransitionView.layer.addSublayer(trailingTransitionGradient)
        addSubview(trailingTransitionView)

        updateAddButtonConfiguration()
        addButton.accessibilityLabel = NSLocalizedString("New Tab", comment: "Add editor tab accessibility label")
        addButton.accessibilityHint = NSLocalizedString("Creates a new untitled tab", comment: "Add editor tab accessibility hint")
        addButton.addTarget(self, action: #selector(addTab), for: .touchUpInside)
        addSubview(addButton)

        separator.backgroundColor = .separator.withAlphaComponent(0.45)
        separator.isAccessibilityElement = false
        addSubview(separator)
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// iOS 26 and later draw New Tab as a Liquid Glass circle.
    private func updateAddButtonConfiguration() {
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = .glass()
            configuration.cornerStyle = .capsule
        } else {
            configuration = .plain()
        }
        configuration.image = UIImage(systemName: "plus")
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: isCollapsed ? 11 : 13,
            weight: .semibold
        )
        configuration.contentInsets = .zero
        addButton.configuration = configuration
    }

    /// The leading inset that keeps tabs clear of the iPadOS window controls.
    private var leadingContentInset: CGFloat {
        if #available(iOS 26.0, *) {
            let insets = directionalEdgeInsets(for: .margins(cornerAdaptation: .horizontal))
            return max(directionalLayoutMargins.leading, insets.leading)
        }
        return directionalLayoutMargins.leading
    }

    private var trailingContentInset: CGFloat {
        let accessory = max(0, trailingAccessoryWidth)
        if #available(iOS 26.0, *) {
            let insets = directionalEdgeInsets(for: .margins(cornerAdaptation: .horizontal))
            return max(directionalLayoutMargins.trailing, insets.trailing) + accessory
        }
        return directionalLayoutMargins.trailing + accessory
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutMarginsDidChange() {
        super.layoutMarginsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = max(1, traitCollection.displayScale)
        let separatorHeight = 1 / scale
        let leadingInset = leadingContentInset
        let buttonWidth: CGFloat = 44
        let trailingInset = trailingContentInset
        let transitionWidth: CGFloat = 2
        let buttonX = max(leadingInset, bounds.width - trailingInset - buttonWidth)
        let contentHeight = max(0, bounds.height - separatorHeight)
        // A Liquid Glass circle centered in the 44 pt touch column.
        let buttonDiameter = min(contentHeight - 4, isCollapsed ? 22 : 28)
        let buttonSide = max(0, buttonDiameter)

        separator.frame = CGRect(x: 0, y: bounds.height - separatorHeight, width: bounds.width, height: separatorHeight)
        addButtonColumnFrame = CGRect(x: buttonX, y: 0, width: buttonWidth, height: contentHeight)
        addButton.frame = CGRect(
            x: buttonX + (buttonWidth - buttonSide) / 2,
            y: (contentHeight - buttonSide) / 2,
            width: buttonSide,
            height: buttonSide
        )
        scrollView.frame = CGRect(
            x: leadingInset,
            y: 0,
            width: max(0, buttonX - transitionWidth - leadingInset),
            height: contentHeight
        )
        trailingTransitionView.frame = CGRect(
            x: scrollView.frame.maxX,
            y: 0,
            width: max(0, buttonX - scrollView.frame.maxX),
            height: max(0, bounds.height - separatorHeight)
        )
        trailingTransitionGradient.frame = trailingTransitionView.bounds
        layoutTabs(viewportWidth: scrollView.bounds.width)
        // Frame changes (rotation, split-view resizing, keyboard chrome) can
        // preserve an old content offset. Re-apply the selected-tab invariant
        // after the new viewport has been laid out.
        scrollSelectedTabToVisible()
        updateTrailingTransitionVisibility()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateTrailingTransitionVisibility()
    }

    func setTrailingTransitionColor(_ color: UIColor, opacity: CGFloat) {
        let resolvedOpacity = min(max(opacity, 0), 1)
        trailingTransitionGradient.colors = [
            color.withAlphaComponent(0).cgColor,
            color.withAlphaComponent(resolvedOpacity).cgColor
        ]
    }

    func apply(
        tabs: [MobileNativeFileTabSnapshot],
        selectedTabID: UUID?,
    ) {
        let incomingIDs = Set(tabs.map(\.id))
        for staleID in tabViewsByID.keys.filter({ !incomingIDs.contains($0) }) {
            tabViewsByID.removeValue(forKey: staleID)?.removeFromSuperview()
        }

        orderedTabIDs = tabs.map(\.id)
        self.selectedTabID = selectedTabID

        for snapshot in tabs {
            let tabView: MobileNativeFileTabItemView
            if let existing = tabViewsByID[snapshot.id] {
                tabView = existing
            } else {
                tabView = MobileNativeFileTabItemView(tabID: snapshot.id)
                tabView.onSelect = { [weak self] id in self?.onSelect?(id) }
                tabView.onClose = { [weak self] id in self?.onClose?(id) }
                tabView.onRename = { [weak self] id in self?.onRename?(id) }
                tabView.onMove = { [weak self] source, destination, before in
                    self?.onMove?(source, destination, before)
                }
                tabViewsByID[snapshot.id] = tabView
                tabsView.addSubview(tabView)
            }
            tabView.apply(
                snapshot: snapshot,
                isSelected: snapshot.id == selectedTabID,
                // Keep tab interaction consistent across iPhone and iPad.
                // The same drag/drop implementation supports both sizes.
                allowsReordering: true,
                isCompact: isCollapsed
            )
        }

        for (index, id) in orderedTabIDs.enumerated() {
            guard let tabView = tabViewsByID[id] else { continue }
            tabsView.insertSubview(tabView, at: index)
        }

        setNeedsLayout()
        layoutIfNeeded()
        scrollSelectedTabToVisible()
    }

    private func layoutTabs(viewportWidth: CGFloat) {
        let count = orderedTabIDs.count
        guard count > 0 else {
            tabsView.frame = CGRect(x: 0, y: 0, width: viewportWidth, height: scrollView.bounds.height)
            scrollView.contentSize = tabsView.bounds.size
            return
        }

        let spacing: CGFloat = 5
        let totalSpacing = spacing * CGFloat(max(0, count - 1))
        let isPhone = traitCollection.userInterfaceIdiom == .phone
        let maximumWidth: CGFloat = isPhone ? 240 : 188
        let minimumWidth: CGFloat = isPhone ? 160 : (traitCollection.horizontalSizeClass == .regular ? 136 : 104)
        let tabWidths = orderedTabIDs.map { id in
            guard let tabView = tabViewsByID[id] else { return minimumWidth }
            return min(maximumWidth, max(minimumWidth, tabView.preferredTabWidth + (isPhone ? 14 : 0)))
        }
        let contentWidth = max(viewportWidth, tabWidths.reduce(0, +) + totalSpacing)
        tabsView.frame = CGRect(x: 0, y: 0, width: contentWidth, height: scrollView.bounds.height)
        scrollView.contentSize = tabsView.bounds.size
        let maximumOffset = max(0, contentWidth - viewportWidth)
        if scrollView.contentOffset.x > maximumOffset {
            scrollView.setContentOffset(
                CGPoint(x: maximumOffset, y: scrollView.contentOffset.y),
                animated: false
            )
        }
        var x: CGFloat = 0
        let verticalInset: CGFloat = isCollapsed ? 3 : (isPhone ? 5 : 4)
        let minimumTabHeight: CGFloat = isCollapsed ? 20 : (isPhone ? 28 : 26)
        for (index, id) in orderedTabIDs.enumerated() {
            let tabWidth = tabWidths[index]
            tabViewsByID[id]?.frame = CGRect(
                x: x,
                y: verticalInset,
                width: tabWidth,
                height: max(minimumTabHeight, tabsView.bounds.height - verticalInset * 2)
            )
            x += tabWidth + spacing
        }
    }

    private func scrollSelectedTabToVisible() {
        guard let selectedTabID, let selectedView = tabViewsByID[selectedTabID] else { return }
        // `selectedView.frame` is in `tabsView` coordinates while the scroll
        // view's bounds origin changes with contentOffset. Convert first so a
        // tab selected beside the left edge is measured in the actual viewport
        // rather than against stale content coordinates.
        let tabRect = selectedView.convert(selectedView.bounds, to: scrollView)
        let visibleBounds = scrollView.bounds.insetBy(dx: 6, dy: 0)
        guard !visibleBounds.contains(tabRect) else { return }

        let viewportWidth = scrollView.bounds.width
        let maximumOffset = max(0, scrollView.contentSize.width - viewportWidth)
        let leadingTarget = max(0, selectedView.frame.minX - 6)
        let trailingTarget = min(maximumOffset, selectedView.frame.maxX + 6 - viewportWidth)
        let targetOffset: CGFloat
        if tabRect.minX < visibleBounds.minX {
            targetOffset = leadingTarget
        } else {
            targetOffset = trailingTarget
        }

        // Use one explicit, clamped offset instead of scrollRectToVisible so
        // a rapid right-to-left selection cancels the prior animation and
        // cannot leave the first tab partially clipped.
        let clampedTarget = min(max(0, targetOffset), maximumOffset)
        scrollView.setContentOffset(
            CGPoint(x: clampedTarget, y: scrollView.contentOffset.y),
            // Keep selection deterministic at either edge. A pending
            // animation can leave the leading tab partially clipped.
            animated: false
        )
    }

    private func updateTrailingTransitionVisibility() {
        let maximumOffset = max(0, scrollView.contentSize.width - scrollView.bounds.width)
        trailingTransitionView.isHidden = maximumOffset <= 0 || scrollView.contentOffset.x >= maximumOffset - 0.5
    }

    func selectTabForTesting(_ id: UUID) { onSelect?(id) }
    func closeTabForTesting(_ id: UUID) { onClose?(id) }
    func renameTabForTesting(_ id: UUID) { tabViewsByID[id]?.renameIfAllowed() }
    func moveTabForTesting(_ source: UUID, destination: UUID, before: Bool) {
        onMove?(source, destination, before)
    }
    func addTabForTesting() { onAdd?() }

    func visualStateForTesting(_ id: UUID) -> (selected: Bool, previous: Bool, dirty: Bool)? {
        tabViewsByID[id]?.visualStateForTesting
    }

    func accessibilityStateForTesting(_ id: UUID) -> (label: String?, traits: UIAccessibilityTraits)? {
        guard let view = tabViewsByID[id] else { return nil }
        return (view.accessibilityLabel, view.accessibilityTraits)
    }

    func accessibilityActionsForTesting(_ id: UUID) -> [String]? {
        tabViewsByID[id]?.accessibilityCustomActions?.map(\.name)
    }

    func tabFrameForTesting(_ id: UUID) -> CGRect? { tabViewsByID[id]?.frame }
    func tabFrameInScrollViewForTesting(_ id: UUID) -> CGRect? {
        guard let tabView = tabViewsByID[id] else { return nil }
        return tabView.convert(tabView.bounds, to: scrollView)
    }

    var addButtonFrameForTesting: CGRect { addButtonColumnFrame }
    var addButtonGlassFrameForTesting: CGRect { addButton.frame }
    var scrollViewFrameForTesting: CGRect { scrollView.frame }
    var trailingTransitionFrameForTesting: CGRect { trailingTransitionView.frame }
    var trailingTransitionAcceptsTouchesForTesting: Bool { trailingTransitionView.isUserInteractionEnabled }
    var trailingTransitionIsVisibleForTesting: Bool { !trailingTransitionView.isHidden }
    var horizontalContentOffsetForTesting: CGFloat { scrollView.contentOffset.x }
    var horizontalContentWidthForTesting: CGFloat { scrollView.contentSize.width }
    func setContentOffsetForTesting(x: CGFloat) {
        scrollView.setContentOffset(CGPoint(x: x, y: scrollView.contentOffset.y), animated: false)
    }

    @objc private func addTab() {
        onAdd?()
    }
}

/// Keeps a 44 pt touch target around the smaller glass New Tab circle.
private final class MobileTabBarHitExpandingButton: UIButton {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let dx = min(0, (bounds.width - 44) / 2)
        let dy = min(0, (bounds.height - 44) / 2)
        return bounds.insetBy(dx: dx, dy: dy).contains(point)
    }
}

@MainActor
private final class MobileNativeFileTabItemView: UIControl, UIDragInteractionDelegate, UIDropInteractionDelegate {
    let tabID: UUID
    var onSelect: ((UUID) -> Void)?
    var onClose: ((UUID) -> Void)?
    var onRename: ((UUID) -> Void)?
    var onMove: ((UUID, UUID, Bool) -> Void)?
    var allowsReordering = false {
        didSet {
            dragInteraction.isEnabled = allowsReordering
            updateAccessibilityActions()
        }
    }

    private let remoteLabel = UILabel()
    private let titleLabel = UILabel()
    private let lockImage = UIImageView()
    private let dirtyIndicator = UIView()
    private let closeButton = UIButton(type: .system)
    private let selectionIndicator = UIView()
    private lazy var dragInteraction = UIDragInteraction(delegate: self)
    private lazy var dropInteraction = UIDropInteraction(delegate: self)
    private var snapshot: MobileNativeFileTabSnapshot?
    private var isCurrentSelection = false
    private var isCompact = false
    private var insertionBefore: Bool?

    /// Compact tabs show a close button only on the current tab.
    private var showsCloseButton: Bool { !isCompact || isCurrentSelection }
    private var closeColumnWidth: CGFloat {
        guard showsCloseButton else { return 0 }
        return isCompact ? 28 : 44
    }

    var preferredTabWidth: CGFloat {
        let titleWidth = titleLabel.intrinsicContentSize.width
        let remoteWidth: CGFloat = snapshot?.isRemote == true ? 49 : 0
        let lockWidth: CGFloat = snapshot?.isReadOnly == true ? 17 : 0
        let dirtyWidth: CGFloat = snapshot?.isDirty == true ? 11 : 0
        return titleWidth + closeColumnWidth + 6 + remoteWidth + lockWidth + dirtyWidth
    }

    var visualStateForTesting: (selected: Bool, previous: Bool, dirty: Bool) {
        (isCurrentSelection, false, snapshot?.isDirty == true)
    }

    init(tabID: UUID) {
        self.tabID = tabID
        super.init(frame: .zero)
        layer.cornerCurve = .continuous
        layer.cornerRadius = 8
        layer.borderWidth = 0.5
        clipsToBounds = false
        isAccessibilityElement = true
        accessibilityTraits = .button
        addTarget(self, action: #selector(selectTab), for: .touchUpInside)

        remoteLabel.text = NSLocalizedString("Remote", comment: "Remote file tab badge")
        remoteLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: .systemFont(ofSize: 9, weight: .semibold),
            maximumPointSize: 13
        )
        remoteLabel.adjustsFontForContentSizeCategory = true
        remoteLabel.textColor = .secondaryLabel
        remoteLabel.textAlignment = .center
        remoteLabel.layer.cornerRadius = 5
        remoteLabel.layer.backgroundColor = UIColor.tintColor.withAlphaComponent(0.12).cgColor
        remoteLabel.clipsToBounds = true
        remoteLabel.isAccessibilityElement = false
        addSubview(remoteLabel)

        titleLabel.font = scaledTitleFont(weight: .regular)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .secondaryLabel
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.numberOfLines = 1
        titleLabel.isAccessibilityElement = false
        addSubview(titleLabel)

        lockImage.image = UIImage(systemName: "lock.fill")
        lockImage.tintColor = .secondaryLabel
        lockImage.contentMode = .scaleAspectFit
        lockImage.isAccessibilityElement = false
        addSubview(lockImage)

        dirtyIndicator.backgroundColor = .systemOrange
        dirtyIndicator.layer.cornerRadius = 3
        dirtyIndicator.isAccessibilityElement = false
        addSubview(dirtyIndicator)

        var closeConfiguration = UIButton.Configuration.plain()
        closeConfiguration.image = UIImage(systemName: "xmark")
        closeConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        closeConfiguration.contentInsets = .zero
        closeButton.configuration = closeConfiguration
        closeButton.accessibilityHint = NSLocalizedString("Closes this editor tab", comment: "Close editor tab accessibility hint")
        closeButton.addTarget(self, action: #selector(closeTab), for: .touchUpInside)
        addSubview(closeButton)

        selectionIndicator.backgroundColor = .tintColor
        selectionIndicator.layer.cornerRadius = 1
        selectionIndicator.isAccessibilityElement = false
        addSubview(selectionIndicator)

        addInteraction(dragInteraction)
        addInteraction(dropInteraction)
        // UIControl owns a context menu interaction; enable it for the tab menu.
        isContextMenuInteractionEnabled = true
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            var actions: [UIMenuElement] = []
            if self.snapshot?.canRename == true {
                actions.append(UIAction(
                    title: NSLocalizedString("Rename Tab…", comment: "Rename unsaved tab menu item"),
                    image: UIImage(systemName: "pencil")
                ) { [weak self] _ in self?.renameIfAllowed() })
            }
            actions.append(UIAction(
                title: NSLocalizedString("Close Tab", comment: "Close editor tab menu item"),
                image: UIImage(systemName: "xmark")
            ) { [weak self] _ in self?.closeTab() })
            return UIMenu(children: actions)
        }
    }

    func renameIfAllowed() {
        guard snapshot?.canRename == true else { return }
        onRename?(tabID)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let closeWidth = closeColumnWidth
        let sidePadding: CGFloat = 10
        let remoteWidth: CGFloat = snapshot?.isRemote == true ? 43 : 0
        let lockWidth: CGFloat = snapshot?.isReadOnly == true ? 13 : 0
        let dirtyWidth: CGFloat = snapshot?.isDirty == true ? 6 : 0
        let remoteGap: CGFloat = remoteWidth > 0 ? 6 : 0
        let lockGap: CGFloat = lockWidth > 0 ? 4 : 0
        let dirtyGap: CGFloat = dirtyWidth > 0 ? 5 : 0

        closeButton.frame = CGRect(x: bounds.width - closeWidth, y: 0, width: closeWidth, height: bounds.height)
        let remoteHeight = min(bounds.height, ceil(remoteLabel.intrinsicContentSize.height) + 4)
        remoteLabel.frame = CGRect(
            x: sidePadding,
            y: max(0, (bounds.height - remoteHeight) / 2),
            width: remoteWidth,
            height: remoteHeight
        )
        let titleX = sidePadding + remoteWidth + remoteGap
        let reservedWidth = max(closeWidth, sidePadding) + lockWidth + lockGap + dirtyWidth + dirtyGap + 4
        let titleHeight = min(bounds.height, ceil(titleLabel.intrinsicContentSize.height) + 2)
        titleLabel.frame = CGRect(
            x: titleX,
            y: max(0, (bounds.height - titleHeight) / 2),
            width: max(12, bounds.width - titleX - reservedWidth),
            height: titleHeight
        )
        lockImage.frame = CGRect(
            x: titleLabel.frame.maxX + lockGap,
            y: max(0, bounds.midY - 6.5),
            width: lockWidth,
            height: 13
        )
        dirtyIndicator.frame = CGRect(x: lockImage.frame.maxX + dirtyGap, y: bounds.midY - 3, width: dirtyWidth, height: dirtyWidth)
        selectionIndicator.frame = CGRect(x: 8, y: bounds.height - 2, width: max(0, bounds.width - 16), height: 2)

        if let insertionBefore {
            selectionIndicator.frame = CGRect(
                x: insertionBefore ? -2 : bounds.width,
                y: 3,
                width: 2,
                height: max(0, bounds.height - 6)
            )
        }
    }

    func apply(
        snapshot: MobileNativeFileTabSnapshot,
        isSelected: Bool,
        allowsReordering: Bool,
        isCompact: Bool = false
    ) {
        self.snapshot = snapshot
        isCurrentSelection = isSelected
        self.isCompact = isCompact
        layer.cornerRadius = isCompact ? 6 : 8
        closeButton.isHidden = !showsCloseButton
        titleLabel.text = snapshot.title
        titleLabel.font = scaledTitleFont(weight: isSelected ? .semibold : .regular)
        // Secondary-label gray is too faint over the light editor surface.
        // Keep inactive tabs subordinate without sacrificing filename
        // readability in light mode.
        titleLabel.textColor = isSelected ? .label : UIColor.label.withAlphaComponent(0.72)
        remoteLabel.isHidden = !snapshot.isRemote
        lockImage.isHidden = !snapshot.isReadOnly
        dirtyIndicator.isHidden = !snapshot.isDirty
        closeButton.accessibilityLabel = String.localizedStringWithFormat(
            NSLocalizedString("Close %@", comment: "Close editor tab accessibility label"), snapshot.title
        )
        accessibilityLabel = accessibilityLabel(for: snapshot)
        accessibilityValue = isSelected ? "Selected" : nil
        accessibilityHint = allowsReordering
            ? "Double tap to select. Drag to reorder tabs."
            : "Double tap to select this editor tab."
        accessibilityTraits = isSelected ? [.button, .selected] : .button
        self.allowsReordering = allowsReordering
        updateAppearance()
        setNeedsLayout()
    }

    private func scaledTitleFont(weight: UIFont.Weight) -> UIFont {
        UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: .systemFont(ofSize: isCompact ? 11 : 12, weight: weight),
            maximumPointSize: 18
        )
    }

    override var isHighlighted: Bool {
        didSet { updateAppearance() }
    }

    private func updateAppearance() {
        let fillColor: UIColor
        if isCurrentSelection {
            fillColor = tintColor.withAlphaComponent(0.14)
        } else if isHighlighted {
            fillColor = UIColor.label.withAlphaComponent(0.10)
        } else {
            // Keep inactive tabs legible against both light and dark toolbar
            // materials without introducing the heavy gray slab seen in the
            // system secondary fill on translucent surfaces.
            fillColor = UIColor.label.withAlphaComponent(0.055)
        }
        backgroundColor = fillColor
        layer.borderColor = isCurrentSelection
            ? tintColor.withAlphaComponent(0.28).cgColor
            : UIColor.separator.withAlphaComponent(0.18).cgColor
        selectionIndicator.isHidden = insertionBefore == nil && !isCurrentSelection
        selectionIndicator.backgroundColor = insertionBefore == nil ? tintColor : .systemBlue
    }

    private func updateAccessibilityActions() {
        var actions = [
            UIAccessibilityCustomAction(name: "Close Tab", target: self, selector: #selector(closeForAccessibility))
        ]
        if snapshot?.canRename == true {
            actions.append(UIAccessibilityCustomAction(
                name: NSLocalizedString("Rename Tab…", comment: "Rename unsaved tab menu item"),
                target: self,
                selector: #selector(renameForAccessibility)
            ))
        }
        guard allowsReordering else {
            accessibilityCustomActions = actions
            return
        }
        actions.append(contentsOf: [
            UIAccessibilityCustomAction(name: "Move Tab Left", target: self, selector: #selector(moveLeftForAccessibility)),
            UIAccessibilityCustomAction(name: "Move Tab Right", target: self, selector: #selector(moveRightForAccessibility))
        ])
        accessibilityCustomActions = actions
    }

    private func accessibilityLabel(for snapshot: MobileNativeFileTabSnapshot) -> String {
        var parts = [snapshot.title, snapshot.isRemote ? "remote document" : "local document"]
        if snapshot.isReadOnly { parts.append("read only") }
        if snapshot.isDirty { parts.append("unsaved changes") }
        return parts.joined(separator: ", ")
    }

    @objc private func selectTab() { onSelect?(tabID) }
    @objc private func closeTab() { onClose?(tabID) }

    @objc private func renameForAccessibility() -> Bool {
        renameIfAllowed()
        return true
    }

    @objc private func closeForAccessibility() -> Bool {
        onClose?(tabID)
        return true
    }

    @objc private func moveLeftForAccessibility() -> Bool {
        moveForAccessibility(offset: -1)
    }

    @objc private func moveRightForAccessibility() -> Bool {
        moveForAccessibility(offset: 1)
    }

    private func moveForAccessibility(offset: Int) -> Bool {
        guard let bar = superview?.superview?.superview as? MobileNativeFileTabBarView,
              let index = bar.orderedTabIDs.firstIndex(of: tabID) else { return false }
        let destinationIndex = index + offset
        guard bar.orderedTabIDs.indices.contains(destinationIndex) else { return false }
        onMove?(tabID, bar.orderedTabIDs[destinationIndex], offset < 0)
        return true
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard allowsReordering else { return [] }
        let provider = NSItemProvider(object: tabID.uuidString as NSString)
        let item = UIDragItem(itemProvider: provider)
        item.localObject = tabID
        return [item]
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        guard allowsReordering,
              let sourceID = session.items.first?.localObject as? UUID,
              sourceID != tabID else {
            insertionBefore = nil
            updateAppearance()
            return UIDropProposal(operation: .forbidden)
        }
        insertionBefore = session.location(in: self).x < bounds.midX
        updateAppearance()
        setNeedsLayout()
        return UIDropProposal(operation: .move)
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) {
        insertionBefore = nil
        updateAppearance()
        setNeedsLayout()
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        defer {
            insertionBefore = nil
            updateAppearance()
            setNeedsLayout()
        }
        guard let sourceID = session.items.first?.localObject as? UUID,
              sourceID != tabID else { return }
        onMove?(sourceID, tabID, insertionBefore ?? true)
    }
}
#endif
