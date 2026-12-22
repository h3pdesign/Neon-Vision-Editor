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
    /// Reports the distance from the last tab's right edge to the bar's
    /// right edge, so the toolbar above can end at the same place.
    var onTrailingEdgeInsetChange: ((CGFloat) -> Void)? = nil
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
        view.onTrailingEdgeInsetChange = onTrailingEdgeInsetChange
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
    var onTrailingEdgeInsetChange: ((CGFloat) -> Void)?
    private var lastReportedTrailingEdgeInset: CGFloat?

    private let scrollView = UIScrollView()
    private let tabsView = UIView()
    /// The recessed strip behind the tabs, like the macOS window tab bar.
    private let trackView = UIView()
    /// The tab strip sits on a Liquid Glass capsule on iPhone, iPhone Duo
    /// and iPad, so it picks up the editor theme behind it.
    private lazy var glassTrackView: UIVisualEffectView? = {
        guard #available(iOS 26.0, *) else { return nil }
        let glass = UIGlassEffect()
        glass.isInteractive = false
        let view = UIVisualEffectView(effect: glass)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.clipsToBounds = true
        return view
    }()

    private var usesGlassTrack: Bool {
        glassTrackView != nil
    }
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
        trackView.isUserInteractionEnabled = false
        trackView.isAccessibilityElement = false
        trackView.layer.cornerCurve = .continuous
        trackView.backgroundColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(white: 0, alpha: 0.22)
                : UIColor(white: 0, alpha: 0.055)
        }
        addSubview(trackView)
        if let glassTrackView {
            insertSubview(glassTrackView, belowSubview: trackView)
        }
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
        let trackInset = MobileTabStripMetrics.verticalInset(collapsed: isCollapsed, isPhone: traitCollection.userInterfaceIdiom == .phone)
        trackView.frame = scrollView.frame.insetBy(dx: 0, dy: max(0, trackInset - 2))
        trackView.layer.cornerRadius = isCollapsed ? 7 : 9
        // The toolbar above ends where the tab strip (the last tab) ends.
        let trailingEdgeInset = max(0, (bounds.width - trackView.frame.maxX).rounded())
        if trailingEdgeInset != lastReportedTrailingEdgeInset, let report = onTrailingEdgeInsetChange {
            lastReportedTrailingEdgeInset = trailingEdgeInset
            DispatchQueue.main.async { report(trailingEdgeInset) }
        }
        if usesGlassTrack, let glassTrackView {
            glassTrackView.frame = trackView.frame
            glassTrackView.layer.cornerRadius = trackView.frame.height / 2
            glassTrackView.layer.cornerCurve = .continuous
            glassTrackView.isHidden = false
            trackView.isHidden = true
        } else {
            glassTrackView?.isHidden = true
            trackView.isHidden = false
        }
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
                isCompact: isCollapsed,
                usesCapsuleShape: usesGlassTrack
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

        // Like macOS window tabs: every tab gets the same width and together
        // they fill the row. Past the minimum width the row scrolls.
        let spacing: CGFloat = 0
        let isPhone = traitCollection.userInterfaceIdiom == .phone
        let minimumWidth = MobileTabStripMetrics.minimumTabWidth(
            isPhone: isPhone,
            regularWidth: traitCollection.horizontalSizeClass == .regular
        )
        let tabWidth = MobileTabStripMetrics.equalTabWidth(
            viewportWidth: viewportWidth,
            tabCount: count,
            minimumWidth: minimumWidth
        )
        let tabWidths = Array(repeating: tabWidth, count: count)
        let contentWidth = max(viewportWidth, tabWidth * CGFloat(count))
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
        let verticalInset = MobileTabStripMetrics.verticalInset(collapsed: isCollapsed, isPhone: isPhone)
        let minimumTabHeight: CGFloat = isCollapsed ? 20 : (isPhone ? 28 : 26)
        let selectedIndex = selectedTabID.flatMap { orderedTabIDs.firstIndex(of: $0) }
        for (index, id) in orderedTabIDs.enumerated() {
            let tabWidth = tabWidths[index]
            // A divider separates two unselected neighbours, as on the Mac.
            let isLast = index == count - 1
            tabViewsByID[id]?.showsTrailingDivider = !isLast &&
                index != selectedIndex && index + 1 != selectedIndex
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
    func showsTrailingDividerForTesting(_ id: UUID) -> Bool? { tabViewsByID[id]?.showsTrailingDividerForTesting }
    func showsInactiveChipForTesting(_ id: UUID) -> Bool? { tabViewsByID[id]?.showsInactiveChipForTesting }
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

/// Sizes of the Mac-style tab strip.
enum MobileTabStripMetrics {
    static func minimumTabWidth(isPhone: Bool, regularWidth: Bool) -> CGFloat {
        isPhone ? 128 : (regularWidth ? 136 : 120)
    }

    static func equalTabWidth(viewportWidth: CGFloat, tabCount: Int, minimumWidth: CGFloat) -> CGFloat {
        guard tabCount > 0 else { return minimumWidth }
        return max(minimumWidth, floor(viewportWidth / CGFloat(tabCount)))
    }

    static func verticalInset(collapsed: Bool, isPhone: Bool) -> CGFloat {
        collapsed ? 3 : (isPhone ? 5 : 4)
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
    private let dividerView = UIView()
    /// Inactive tabs sit on their own faint chip, inset from their neighbours,
    /// so each one reads as a separate tab instead of one continuous strip.
    private let inactiveChip = CALayer()
    private var isHovered = false
    private lazy var dragInteraction = UIDragInteraction(delegate: self)
    private lazy var dropInteraction = UIDropInteraction(delegate: self)
    private var snapshot: MobileNativeFileTabSnapshot?
    private var isCurrentSelection = false
    private var isCompact = false
    private var usesCapsuleShape = false
    private var insertionBefore: Bool?

    /// A thin line after the tab when neither it nor its neighbour is selected.
    var showsTrailingDivider = false {
        didSet {
            guard showsTrailingDivider != oldValue else { return }
            dividerView.isHidden = !showsTrailingDivider
        }
    }

    /// Like macOS tabs, the close button sits at the leading edge: always on
    /// the current tab, on hover elsewhere. Unsaved tabs show a dot there.
    private var showsCloseButton: Bool { isCurrentSelection || isHovered }
    private var showsDirtyDot: Bool { snapshot?.isDirty == true && !showsCloseButton }
    private var closeColumnWidth: CGFloat { isCompact ? 22 : 26 }

    var preferredTabWidth: CGFloat {
        let titleWidth = titleLabel.intrinsicContentSize.width
        let remoteWidth: CGFloat = snapshot?.isRemote == true ? 49 : 0
        let lockWidth: CGFloat = snapshot?.isReadOnly == true ? 17 : 0
        let dirtyWidth: CGFloat = snapshot?.isDirty == true ? 11 : 0
        return titleWidth + closeColumnWidth * 2 + remoteWidth + lockWidth + dirtyWidth
    }

    var visualStateForTesting: (selected: Bool, previous: Bool, dirty: Bool) {
        (isCurrentSelection, false, snapshot?.isDirty == true)
    }

    var showsTrailingDividerForTesting: Bool { showsTrailingDivider }
    var showsInactiveChipForTesting: Bool { !inactiveChip.isHidden }

    init(tabID: UUID) {
        self.tabID = tabID
        super.init(frame: .zero)
        layer.cornerCurve = .continuous
        layer.cornerRadius = 7
        layer.borderWidth = 0
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 0.5)
        layer.shadowRadius = 1.5
        clipsToBounds = false
        inactiveChip.cornerCurve = .continuous
        layer.insertSublayer(inactiveChip, at: 0)
        dividerView.backgroundColor = UIColor.separator.withAlphaComponent(0.55)
        dividerView.isUserInteractionEnabled = false
        dividerView.isAccessibilityElement = false
        dividerView.isHidden = true
        addSubview(dividerView)
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            self.updateAppearance()
        }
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

        dirtyIndicator.backgroundColor = UIColor.label.withAlphaComponent(0.6)
        dirtyIndicator.layer.cornerRadius = 3.5
        dirtyIndicator.isAccessibilityElement = false
        addSubview(dirtyIndicator)

        var closeConfiguration = UIButton.Configuration.plain()
        closeConfiguration.image = UIImage(systemName: "xmark")
        closeConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        closeConfiguration.baseForegroundColor = .secondaryLabel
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
        if usesCapsuleShape {
            layer.cornerRadius = bounds.height / 2
        }
        let chipFrame = bounds.insetBy(dx: Self.inactiveChipInset, dy: 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        inactiveChip.frame = chipFrame
        inactiveChip.cornerRadius = usesCapsuleShape ? chipFrame.height / 2 : layer.cornerRadius
        CATransaction.commit()
        // Mac layout: close (or the unsaved dot) at the leading edge and the
        // title centred in the space between two equal side columns.
        let sideWidth = closeColumnWidth
        let remoteWidth: CGFloat = snapshot?.isRemote == true ? 43 : 0
        let lockWidth: CGFloat = snapshot?.isReadOnly == true ? 11 : 0
        let remoteGap: CGFloat = remoteWidth > 0 ? 5 : 0
        let lockGap: CGFloat = lockWidth > 0 ? 4 : 0

        closeButton.frame = CGRect(x: 2, y: 0, width: sideWidth, height: bounds.height)
        dirtyIndicator.frame = CGRect(x: 2 + (sideWidth - 7) / 2, y: bounds.midY - 3.5, width: 7, height: 7)

        let available = max(12, bounds.width - sideWidth * 2 - 4)
        let titleHeight = min(bounds.height, ceil(titleLabel.intrinsicContentSize.height) + 2)
        let titleWidth = min(
            ceil(titleLabel.intrinsicContentSize.width),
            max(12, available - remoteWidth - remoteGap - lockWidth - lockGap)
        )
        let groupWidth = remoteWidth + remoteGap + titleWidth + lockGap + lockWidth
        var x = (bounds.width - groupWidth) / 2
        let remoteHeight = min(bounds.height, ceil(remoteLabel.intrinsicContentSize.height) + 4)
        remoteLabel.frame = CGRect(x: x, y: max(0, (bounds.height - remoteHeight) / 2), width: remoteWidth, height: remoteHeight)
        x += remoteWidth + remoteGap
        titleLabel.frame = CGRect(x: x, y: max(0, (bounds.height - titleHeight) / 2), width: titleWidth, height: titleHeight)
        x += titleWidth + lockGap
        lockImage.frame = CGRect(x: x, y: max(0, bounds.midY - 5.5), width: lockWidth, height: 11)

        let scale = max(1, traitCollection.displayScale)
        dividerView.frame = CGRect(
            x: bounds.width - 1 / scale,
            y: bounds.height * 0.25,
            width: 1 / scale,
            height: bounds.height * 0.5
        )
        selectionIndicator.frame = .zero

        if let insertionBefore {
            selectionIndicator.frame = CGRect(
                x: insertionBefore ? -2 : bounds.width,
                y: 3,
                width: 2,
                height: max(0, bounds.height - 6)
            )
        }
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        let hovering = recognizer.state == .began || recognizer.state == .changed
        guard hovering != isHovered else { return }
        isHovered = hovering
        updateAppearance()
        setNeedsLayout()
    }

    func apply(
        snapshot: MobileNativeFileTabSnapshot,
        isSelected: Bool,
        allowsReordering: Bool,
        isCompact: Bool = false,
        usesCapsuleShape: Bool = false
    ) {
        self.snapshot = snapshot
        isCurrentSelection = isSelected
        self.isCompact = isCompact
        self.usesCapsuleShape = usesCapsuleShape
        layer.cornerRadius = isCompact ? 5 : 7
        titleLabel.text = snapshot.title
        titleLabel.font = scaledTitleFont(weight: isSelected ? .semibold : .regular)
        // Secondary-label gray is too faint over the light editor surface.
        // Keep inactive tabs subordinate without sacrificing filename
        // readability in light mode.
        titleLabel.textColor = isSelected ? .label : UIColor.label.withAlphaComponent(0.72)
        remoteLabel.isHidden = !snapshot.isRemote
        lockImage.isHidden = !snapshot.isReadOnly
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
            for: .systemFont(ofSize: isCompact ? 12 : 13, weight: weight),
            maximumPointSize: 18
        )
    }

    override var isHighlighted: Bool {
        didSet { updateAppearance() }
    }

    /// The current tab is raised above the strip, like the selected macOS tab.
    private static let selectedFill = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.24)
            : UIColor(white: 1, alpha: 0.85)
    }

    /// Gap on each side of an inactive tab's chip (2 pt between neighbours).
    static let inactiveChipInset: CGFloat = 1

    /// Fill and edge of an inactive tab's chip; pressing or hovering makes it stronger.
    static func inactiveChipColors(dark: Bool, emphasized: Bool) -> (fill: UIColor, border: UIColor) {
        let fill: CGFloat = dark ? (emphasized ? 0.10 : 0.04) : (emphasized ? 0.08 : 0.03)
        let border: CGFloat = dark ? 0.16 : 0.11
        return (UIColor(white: dark ? 1 : 0, alpha: fill), UIColor(white: dark ? 1 : 0, alpha: border))
    }

    private func updateAppearance() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        backgroundColor = isCurrentSelection ? Self.selectedFill : .clear
        inactiveChip.isHidden = isCurrentSelection
        let chip = Self.inactiveChipColors(dark: isDark, emphasized: isHighlighted || isHovered)
        inactiveChip.backgroundColor = chip.fill.cgColor
        inactiveChip.borderColor = chip.border.cgColor
        inactiveChip.borderWidth = 1 / max(1, traitCollection.displayScale)
        // The chips separate the tabs, so the Mac-style divider line is not needed.
        dividerView.alpha = 0
        layer.shadowOpacity = isCurrentSelection ? (isDark ? 0.35 : 0.14) : 0
        closeButton.isHidden = !showsCloseButton
        dirtyIndicator.isHidden = !showsDirtyDot
        selectionIndicator.isHidden = insertionBefore == nil
        selectionIndicator.backgroundColor = .systemBlue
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
