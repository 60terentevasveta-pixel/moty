import shutil
import sys
from pathlib import Path


checkout, assets = map(Path, sys.argv[1:3])
peer_info = checkout / "submodules/TelegramUI/Components/PeerInfo"
legacy = peer_info / "PeerInfoScreen/Sources"
sources = peer_info / "ProfileScreen/Sources"
core = sources / "PageCore"

# Both frontends build the same editor and read the same per-account, per-peer storage.
for name in (
    "GlassgramProfileTree.swift",
    "GlassgramLocalGiftCollectionController.swift",
    "GlassgramStarsCatalogController.swift",
    "GlassgramProfileMediaView.swift",
):
    shutil.copyfile(legacy / name, sources / name)
shutil.copyfile(assets / "profile-tree-v2.swift", sources / "GlassgramProfileTreeHeaderV2.swift")


def patch(source, replacements):
    text = source.read_text(encoding="utf-8")
    for before, after in replacements:
        if text.count(before) != 1:
            raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
        text = text.replace(before, after, 1)
    source.write_text(text, encoding="utf-8", newline="\n")


patch(peer_info / "ProfileModel/Sources/ProfileHeaderLayout.swift", [
    (
        "    public var musicIslandWidth: CGFloat = 0.0",
        """    public var musicIslandWidth: CGFloat = 0.0
    public var glassgramShowsTree: Bool = false
    public var glassgramTreeControlsWidth: CGFloat = 0.0""",
    ),
    (
        "    public let contentBottom: CGFloat",
        """    public let contentBottom: CGFloat
    public var glassgramTreeFrame: CGRect? = nil
    public var glassgramTreeControlsFrame: CGRect? = nil""",
    ),
    (
        """    let avatarFrame = CGRect(x: cx - M.avatarSize / 2.0, y: row + M.avatarCenterOffset - M.avatarSize / 2.0, width: M.avatarSize, height: M.avatarSize)
    let nameCenterY = row + M.nameCenterOffset + below / 2.0""",
        """    let avatarSize = M.avatarSize * (input.glassgramShowsTree ? 0.60 : 1.0)
    let avatarX = cx + (input.glassgramShowsTree ? min(56.0, bandWidth * 0.17) : 0.0)
    let avatarY = row + M.avatarCenterOffset + (input.glassgramShowsTree ? 43.0 : 0.0)
    let avatarFrame = CGRect(x: avatarX - avatarSize / 2.0, y: avatarY - avatarSize / 2.0, width: avatarSize, height: avatarSize)
    let treeFrame = input.glassgramShowsTree ? CGRect(x: cx - 83.0, y: row - 16.0, width: 156.0, height: 156.0) : nil
    let treeTitleInset: CGFloat = input.glassgramShowsTree ? 24.0 : 0.0
    let nameCenterY = row + M.nameCenterOffset + below / 2.0 + treeTitleInset""",
    ),
    (
        "    let statusCenterY = row + M.statusCenterOffset + below",
        "    let statusCenterY = row + M.statusCenterOffset + below + treeTitleInset",
    ),
    (
        """    if hasIsland || hasBalance {
        let available = max(0.0, bandWidth - 2.0 * M.cardHorizontalInset)
        let rowY = statusCenterY + ProfileMusicIslandMetrics.belowStatus
        let rowHeight = ProfileMusicIslandMetrics.height
        let balanceWidth = hasBalance ? min(input.balancePillSize.width, available) : 0.0
        let gap = hasIsland && hasBalance ? M.musicRowGap : 0.0
        let islandWidth = hasIsland ? min(input.musicIslandWidth, max(0.0, available - balanceWidth - gap)) : 0.0
        var x = cx - (islandWidth + gap + balanceWidth) / 2.0""",
        """    let available = max(0.0, bandWidth - 2.0 * M.cardHorizontalInset)
    let rowY = statusCenterY + ProfileMusicIslandMetrics.belowStatus
    let rowHeight = ProfileMusicIslandMetrics.height
    let controlsWidth = min(input.glassgramTreeControlsWidth, available)
    let balanceBelow = hasBalance && controlsWidth > 0.0
    let balanceInline = hasBalance && !balanceBelow
    let controlsInline = controlsWidth > 0.0 && (!hasIsland || available - controlsWidth - M.musicRowGap >= 104.0)
    let controlsGap = controlsInline && hasIsland ? M.musicRowGap : 0.0
    var treeControlsFrame: CGRect?
    if hasIsland || balanceInline || controlsInline {
        let balanceWidth = balanceInline ? min(input.balancePillSize.width, available) : 0.0
        let gap = hasIsland && balanceInline ? M.musicRowGap : 0.0
        let inlineWidth = controlsInline ? controlsWidth + controlsGap : 0.0
        let islandWidth = hasIsland ? min(input.musicIslandWidth, max(0.0, available - balanceWidth - gap - inlineWidth)) : 0.0
        var x = cx - (islandWidth + gap + balanceWidth + inlineWidth) / 2.0""",
    ),
    (
        """        if hasBalance {
            balancePillFrame = CGRect(x: x, y: rowY, width: balanceWidth, height: rowHeight)
        }""",
        """        if balanceInline {
            balancePillFrame = CGRect(x: x, y: rowY, width: balanceWidth, height: rowHeight)
        }""",
    ),
    (
        """        rowInset = ProfileMusicIslandMetrics.push
    }

    let buttonsTop""",
        """        if controlsInline {
            treeControlsFrame = CGRect(x: x + controlsGap, y: rowY, width: controlsWidth, height: rowHeight)
        }
        rowInset = ProfileMusicIslandMetrics.push
    }
    if controlsWidth > 0.0 && !controlsInline {
        treeControlsFrame = CGRect(x: cx - controlsWidth / 2.0, y: rowY + rowInset, width: controlsWidth, height: rowHeight)
        rowInset += ProfileMusicIslandMetrics.push
    }
    if balanceBelow {
        let balanceWidth = min(input.balancePillSize.width, available)
        balancePillFrame = CGRect(x: cx - balanceWidth / 2.0, y: rowY + rowInset, width: balanceWidth, height: rowHeight)
        rowInset += ProfileMusicIslandMetrics.push
    }

    let buttonsTop""",
    ),
    (
        "        contentBottom: contentBottom\n",
        """        contentBottom: contentBottom,
        glassgramTreeFrame: treeFrame,
        glassgramTreeControlsFrame: treeControlsFrame
""",
    ),
])

patch(peer_info / "ProfileModel/Sources/ProfileCollapse.swift", [
    (
        "    let pillInset = header.balancePillFrame != nil ? ProfileMusicIslandMetrics.push : 0.0",
        """    let pillInset: CGFloat
    if let controls = header.glassgramTreeControlsFrame {
        let firstRowY = header.statusCenterY + ProfileMusicIslandMetrics.belowStatus
        let lastRowY = max(controls.minY, header.balancePillFrame?.minY ?? firstRowY)
        pillInset = lastRowY - firstRowY + ProfileMusicIslandMetrics.push
    } else {
        pillInset = header.balancePillFrame != nil ? ProfileMusicIslandMetrics.push : 0.0
    }""",
    ),
])

patch(core / "ProfilePageCore.swift", [
    (
        "    let headerView: ProfileHeaderView",
        """    let headerView: ProfileHeaderView
    let glassgramProfileMedia = GlassgramProfileMediaView(frame: .zero)
    let glassgramTreeHeader = GlassgramProfileTreeHeaderV2(frame: .zero)""",
    ),
    (
        "        self.pageScroller.contentView.addSubview(self.headerView)",
        """        self.pageScroller.contentView.addSubview(self.headerView)
        self.glassgramProfileMedia.isHidden = true
        self.headerView.insertSubview(self.glassgramProfileMedia, at: 0)
        self.headerView.addSubview(self.glassgramTreeHeader)""",
    ),
])

patch(core / "ProfilePageCore+Layout.swift", [
    (
        "        let nameLines = ProfileHeaderView.nameLines(snapshot: snapshot,",
        """        input.glassgramTreeControlsWidth = self.glassgramTreeHeader.configure(context: context, peer: page.headerPeer, active: !snapshot.isMediaOnly && !self.isEditing && !self.isSelecting)
        input.glassgramShowsTree = self.glassgramTreeHeader.hasTree
        let nameLines = ProfileHeaderView.nameLines(snapshot: snapshot,""",
    ),
    (
        "        self.updateMusicIsland(frame: layout.musicIslandFrame,",
        """        transition.setFrame(view: self.glassgramTreeHeader, frame: CGRect(x: 0.0, y: 0.0, width: availableSize.width, height: layout.contentBottom))
        self.glassgramTreeHeader.place(layout: layout, tint: colors.pillText, isRussian: strings.baseLanguageCode.hasPrefix("ru"), transition: transition)
        let mediaKey = self.glassgramTreeHeader.onAddGifts == nil ? nil : page.headerPeer.map {
            "glassgram.profileMedia." + GlassgramLocalStarGiftStore.collectionKey(peerId: $0.id, accountId: context.account.peerId)
        }
        let mediaBottom = layout.leadingCardFrames.first?.minY ?? layout.cardFrame?.minY ?? layout.contentBottom
        transition.setFrame(view: self.glassgramProfileMedia, frame: CGRect(x: bandMinX, y: 0.0, width: bandWidth, height: mediaBottom))
        self.glassgramProfileMedia.update(identifier: mediaKey, visible: !self.isEditing && !self.isSearching && !self.isPhotoExpanded && !snapshot.isMediaOnly)
        self.updateMusicIsland(frame: layout.musicIslandFrame,""",
    ),
])

patch(core / "ProfilePageCore+Pass.swift", [
    (
        "        self.applyHeaderCarry(carries ? -input.scroll : 0.0, writer: writer)",
        """        self.applyHeaderCarry(carries ? -input.scroll : 0.0, writer: writer)
        if !self.glassgramTreeHeader.isHidden {
            let treeFade = max(0.0, 1.0 - max(0.0, input.scroll) / 67.0)
            let photoFade = max(0.0, 1.0 - min(1.0, expand * 3.0))
            let alpha: CGFloat = (isSearching || self.isEditing || self.isSelecting) ? 0.0 : treeFade * photoFade
            writer.alpha(self.glassgramTreeHeader, alpha)
            writer.boundsOriginY(self.glassgramTreeHeader, carries ? 0.0 : input.scroll)
        }
        if !self.glassgramProfileMedia.isHidden {
            let alpha: CGFloat = (isSearching || self.isEditing) ? 0.0 : max(0.0, 1.0 - expand)
            writer.alpha(self.glassgramProfileMedia, alpha)
        }""",
    ),
])

patch(core / "ProfilePageCore+Music.swift", [
    (
        "        let frame = pulse.current",
        """        let frame = pulse.current
        if self.glassgramTreeHeader.hasTree {
            self.glassgramTreeHeader.tree.updateMusicPulse(!reduceMotion && !isHidden && !self.isLentToExpansion && pulse.isPlayingAnalysed ? frame.music : nil)
        }""",
    ),
])

patch(sources / "ProfileScreenComponent.swift", [
    (
        "            self.core.host = self",
        """            self.core.host = self
            let treeHeader = self.core.glassgramTreeHeader
            treeHeader.onChange = { [weak self] in
                self?.relayout(transition: .immediate)
            }
            treeHeader.onEdit = { [weak self, weak treeHeader] peerId in
                guard let self, let controller = self.controller, let component = self.component else { return }
                let context = component.data?.peer?.id == peerId ? component.data?.profileGiftsContext : nil
                let editor = GlassgramProfileTreeEditor(context: component.context, peerId: peerId, giftsContext: context)
                editor.profileTreeTarget = { [weak self, weak treeHeader] in
                    self?.layoutIfNeeded()
                    return treeHeader?.tree
                }
                editor.modalPresentationStyle = .overFullScreen
                editor.modalTransitionStyle = .crossDissolve
                editor.modalPresentationCapturesStatusBarAppearance = true
                controller.present(editor, animated: true)
            }
            treeHeader.onAddGifts = { [weak self] peerId in
                guard let self, let controller = self.controller, let component = self.component else { return }
                let collection = GlassgramLocalGiftCollectionController(context: component.context, peerId: peerId)
                let navigation = UINavigationController(rootViewController: collection)
                navigation.modalPresentationStyle = .pageSheet
                controller.present(navigation, animated: true)
            }""",
    ),
])
