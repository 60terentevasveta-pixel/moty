import base64
import shutil
import sys
from pathlib import Path

checkout, assets = map(Path, sys.argv[1:3])
sources = checkout / "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources"
shutil.copyfile(assets / "GlassgramProfileTree.tgs", checkout / "Telegram/Telegram-iOS/Resources/GlassgramProfileTree.tgs")
tree_source = (assets / "profile-tree.swift").read_text(encoding="utf-8")
artwork = base64.b64encode((assets / "profile-tree.png").read_bytes()).decode("ascii")
chunks = ',\n        '.join(f'"{artwork[index:index + 4096]}"' for index in range(0, len(artwork), 4096))
anchor = '"__GLASSGRAM_TREE_ARTWORK__"'
if tree_source.count(anchor) != 1:
    raise RuntimeError("Missing tree artwork placeholder")
(sources / "GlassgramProfileTree.swift").write_text(tree_source.replace(anchor, chunks), encoding="utf-8", newline="\n")
source = sources / "PeerInfoScreen.swift"
text = source.read_text(encoding="utf-8")

def replace(before, after):
    global text
    if text.count(before) != 1:
        raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
    text = text.replace(before, after, 1)

replace(
    "            self?.displaySavedMusic()",
    "            self?.displaySavedMusic(inline: self?.headerNode.glassgramTreePreview.isHidden == false)",
)
replace(
    "        self.headerNode.displaySavedMusic = { [weak self] in",
    """        self.headerNode.glassgramEditTree = { [weak self] in
            self?.glassgramEditTree()
        }
        self.headerNode.displaySavedMusic = { [weak self] in""",
)
replace(
    "    private func displaySavedMusic() {",
    "    private func displaySavedMusic(inline: Bool) {",
)
replace(
    """                if let itemId = state.item.id as? PeerMessagesMediaPlaylistItemId {
                    initialId = itemId.messageId.id
                }
                playlistLocation = .savedMusic(context: savedMusicContext, at: initialId, canReorder: canReorder)""",
    """                if inline {
                    self.context.sharedContext.mediaManager.playlistControl(.playback(.togglePlayPause), type: .music)
                    return
                }
                if let itemId = state.item.id as? PeerMessagesMediaPlaylistItemId {
                    initialId = itemId.messageId.id
                }
                playlistLocation = .savedMusic(context: savedMusicContext, at: initialId, canReorder: canReorder)""",
)
replace(
    """            Queue.mainQueue().after(0.1) {
                let musicController""",
    """            guard !inline else { return }
            Queue.mainQueue().after(0.1) {
                let musicController""",
)

replace(
    "    private var glassgramProfileGiftPeerId: EnginePeer.Id?",
    """    private lazy var glassgramTreeButton: UIButton = {
        let button = UIButton(type: .system)
        button.layer.cornerRadius = 14.0
        button.titleLabel?.font = .systemFont(ofSize: 13.0, weight: .semibold)
        button.addTarget(self, action: #selector(self.glassgramEditTree), for: .touchUpInside)
        return button
    }()
    private var glassgramObservesTree = false

    @objc private func glassgramEditTree() {
        guard GlassgramProfileTree.isEnabled, let controller = self.controller, let peer = self.data?.peer else { return }
        let editor = GlassgramProfileTreeEditor(context: self.context, peerId: peer.id, giftsContext: self.data?.profileGiftsContext, status: peer.emojiStatus)
        editor.profileTreeTarget = { [weak self] in
            guard let self else { return nil }
            self.view.layoutIfNeeded()
            return self.headerNode.glassgramTreePreview
        }
        editor.modalPresentationStyle = .overFullScreen
        editor.modalTransitionStyle = .crossDissolve
        editor.modalPresentationCapturesStatusBarAppearance = true
        controller.present(editor, animated: true)
    }

    @objc private func glassgramRefreshProfileTree() {
        self.headerNode.glassgramInvalidateTree()
        self.requestLayout()
    }

    private func glassgramLayoutProfileTree(y: CGFloat, x: CGFloat, width: CGFloat) -> CGFloat {
        if !self.glassgramObservesTree {
            self.glassgramObservesTree = true
            NotificationCenter.default.addObserver(self, selector: #selector(self.glassgramRefreshProfileTree), name: GlassgramProfileTree.changed, object: nil)
        }
        guard GlassgramProfileTree.isEnabled, !self.headerNode.glassgramShowsTreeEditPill, !self.state.isEditing, let peer = self.data?.peer else {
            self.glassgramTreeButton.isHidden = true
            return 0
        }
        switch peer {
        case .user, .channel:
            break
        default:
            self.glassgramTreeButton.isHidden = true
            return 0
        }
        let ornaments = GlassgramProfileTree.ornaments(key: GlassgramProfileTree.key(peer.id, context: self.context))
        if self.glassgramTreeButton.superview == nil {
            self.scrollNode.view.addSubview(self.glassgramTreeButton)
        }
        self.glassgramTreeButton.isHidden = false
        let buttonWidth = min(162.0, width)
        self.glassgramTreeButton.frame = CGRect(x: x + (width - buttonWidth) * 0.5, y: y + 4.0, width: buttonWidth, height: 30.0)
        self.glassgramTreeButton.setTitle(ornaments.isEmpty ? "🎄 Украсить ёлку" : "🎄 Редактировать ёлку", for: .normal)
        self.glassgramTreeButton.backgroundColor = self.presentationData.theme.list.itemBlocksBackgroundColor
        self.glassgramTreeButton.setTitleColor(self.presentationData.theme.list.itemAccentColor, for: .normal)
        self.scrollNode.view.bringSubviewToFront(self.glassgramTreeButton)
        return 39.0
    }

    private var glassgramProfileGiftPeerId: EnginePeer.Id?""",
)
replace(
    """            contentHeight += headerHeight
            if !self.state.isEditing, case let .user(user) = self.data?.peer {
                let button = self.glassgramProfileGiftButton""",
    """            contentHeight += headerHeight
            contentHeight += self.glassgramLayoutProfileTree(y: contentHeight, x: insets.left, width: layout.size.width - insets.left - insets.right)
            if !self.state.isEditing, !UserDefaults.standard.bool(forKey: GlassgramProfileTree.hideGiftButtonKey), case let .user(user) = self.data?.peer {
                let button = self.glassgramProfileGiftButton""",
)
source.write_text(text, encoding="utf-8", newline="\n")

source = sources / "PeerInfoHeaderNode.swift"
text = source.read_text(encoding="utf-8")
replace(
    "    let backgroundCover = ComponentView<Empty>()",
    """    let backgroundCover = ComponentView<Empty>()
    let glassgramTreePreview: GlassgramProfileTreeView = {
        let tree = GlassgramProfileTreeView(frame: .zero)
        tree.isHidden = true
        return tree
    }()
    private var glassgramTreeKey: String?
    private var glassgramTreeOrnaments: [GlassgramProfileTree.Ornament] = []
    var glassgramEditTree: (() -> Void)?
    var glassgramShowsTreeEditPill: Bool { !self.glassgramTreeEditPill.isHidden }
    private let glassgramTreePlaybackIcon = UIImageView()
    private lazy var glassgramTreeHidePill: UIButton = {
        let button = UIButton(type: .system)
        button.isHidden = true
        button.layer.cornerRadius = 14
        button.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)), for: .normal)
        button.addTarget(self, action: #selector(self.glassgramHideTreePressed), for: .touchUpInside)
        return button
    }()
    private lazy var glassgramTreeEditPill: UIButton = {
        let button = UIButton(type: .system)
        button.isHidden = true
        button.layer.cornerRadius = 14.0
        button.layer.borderWidth = 0.5
        button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        button.addTarget(self, action: #selector(self.glassgramEditTreePressed), for: .touchUpInside)
        return button
    }()

    @objc private func glassgramEditTreePressed() {
        self.glassgramEditTree?()
    }

    @objc private func glassgramHideTreePressed() {
        guard let key = self.glassgramTreeKey else { return }
        GlassgramProfileTree.setHidden(true, key: key)
        NotificationCenter.default.post(name: GlassgramProfileTree.changed, object: nil)
    }

    private func glassgramUpdatePlaybackIcon(isPlaying: Bool) {
        self.glassgramTreePlaybackIcon.image = UIImage(systemName: isPlaying ? "pause.fill" : "play.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold))
    }

    func glassgramInvalidateTree() {
        self.glassgramTreeKey = nil
    }""",
)
replace(
    "        if additive {\n            transition.updateSublayerTransformScaleAdditive(node: self.avatarListNode.avatarContainerNode, scale: avatarScale)",
    """        let glassgramAvatarScale = avatarScale * (glassgramHasTree ? 0.60 : 1.0)
        if additive {
            transition.updateSublayerTransformScaleAdditive(node: self.avatarListNode.avatarContainerNode, scale: glassgramAvatarScale)""",
)
replace(
    """            transition.updateSublayerTransformScaleAdditive(node: self.avatarOverlayNode, scale: avatarScale)
        } else {
            transition.updateSublayerTransformScale(node: self.avatarListNode.avatarContainerNode, scale: avatarScale)
            transition.updateSublayerTransformScale(node: self.avatarOverlayNode, scale: avatarScale)""",
    """            transition.updateSublayerTransformScaleAdditive(node: self.avatarOverlayNode, scale: glassgramAvatarScale)
        } else {
            transition.updateSublayerTransformScale(node: self.avatarListNode.avatarContainerNode, scale: glassgramAvatarScale)
            transition.updateSublayerTransformScale(node: self.avatarOverlayNode, scale: glassgramAvatarScale)""",
)
replace(
    "        let roundAvatarFrame = CGRect(origin: CGPoint(x: avatarCenter.x - roundAvatarSize.width / 2.0, y: -contentOffset + avatarOffset + avatarCenter.y - roundAvatarSize.height / 2.0), size: roundAvatarSize)",
    """        let glassgramOriginalAvatarCenter = CGPoint(x: avatarCenter.x, y: -contentOffset + avatarOffset + avatarCenter.y)
        let glassgramAvatarOffset = glassgramHasTree ? CGPoint(x: roundAvatarSize.width * 0.62, y: roundAvatarSize.height * 0.39) : .zero
        if glassgramHasTree {
            roundAvatarSize.width *= 0.60
            roundAvatarSize.height *= 0.60
        }
        let roundAvatarFrame = CGRect(origin: CGPoint(x: glassgramOriginalAvatarCenter.x + glassgramAvatarOffset.x - roundAvatarSize.width / 2.0, y: glassgramOriginalAvatarCenter.y + glassgramAvatarOffset.y - roundAvatarSize.height / 2.0), size: roundAvatarSize)""",
)
replace(
    "        transition.updateFrameAdditive(node: self.avatarListNode, frame: CGRect(origin: apparentAvatarFrame.center, size: CGSize()))",
    """        transition.updateFrameAdditive(node: self.avatarListNode, frame: CGRect(origin: apparentAvatarFrame.center, size: CGSize()))
        let tree = self.glassgramTreePreview
        if glassgramHasTree, let peer {
            tree.isHidden = false
            if tree.superview == nil {
                tree.isUserInteractionEnabled = false
                self.regularContentNode.view.insertSubview(tree, aboveSubview: self.avatarClippingNode.view)
            }
            let side = min(184.0, avatarFrame.width * 1.49)
            let x = max(stripLeft + 8.0, glassgramOriginalAvatarCenter.x - side * 0.54)
            let y = titleFrame.minY - max(0.0, contentOffset) - side - 5.0
            transition.updateFrame(view: tree, frame: CGRect(x: x, y: y, width: side, height: side))
            tree.setPalette(GlassgramProfileTree.Palette(status: peer.emojiStatus))
            tree.update(self.glassgramTreeOrnaments, context: self.context)
            tree.followMusic(peerId: peer.id, context: self.context)
        } else {
            tree.isHidden = true
        }""",
)
replace(
    "        let musicHeight: CGFloat = hasBackground || self.isAvatarExpanded ? 24.0 : 16.0",
    """        let glassgramCanEditTree: Bool
        switch peer {
        case .user?, .channel?:
            glassgramCanEditTree = GlassgramProfileTree.isEnabled && !self.isAvatarExpanded && !isMediaOnly && !state.isEditing && !isSearching
        default:
            glassgramCanEditTree = false
        }
        if glassgramCanEditTree, let peer {
            let key = GlassgramProfileTree.key(peer.id, context: self.context)
            if self.glassgramTreeKey != key {
                self.glassgramTreeKey = key
                self.glassgramTreeOrnaments = GlassgramProfileTree.ornaments(key: key)
            }
        }
        let glassgramHasTree = glassgramCanEditTree && !self.glassgramTreeOrnaments.isEmpty && self.glassgramTreeKey.map { !GlassgramProfileTree.isHidden(key: $0) } == true
        let glassgramTreeTitleInset: CGFloat = glassgramHasTree ? 27.0 : 0.0
        let glassgramShowsTreePill = glassgramCanEditTree && currentSavedMusic != nil && width >= 294.0
        self.glassgramTreeEditPill.isHidden = !glassgramShowsTreePill
        self.glassgramTreeHidePill.isHidden = !(glassgramShowsTreePill && glassgramHasTree)
        self.glassgramTreePlaybackIcon.isHidden = !(glassgramShowsTreePill && glassgramHasTree)
        let musicHeight: CGFloat = glassgramShowsTreePill ? 28.0 : (hasBackground || self.isAvatarExpanded ? 24.0 : 16.0)""",
)
replace(
    "        var panelWithAvatarHeight: CGFloat = 35.0 + avatarSize + balanceInset",
    "        var panelWithAvatarHeight: CGFloat = 35.0 + avatarSize + balanceInset + glassgramTreeTitleInset",
)
replace(
    "y: avatarFrame.maxY + 9.0 + (subtitleSize.height.isZero ? 11.0 : 0.0)",
    "y: avatarFrame.maxY + 9.0 + glassgramTreeTitleInset + (subtitleSize.height.isZero ? 11.0 : 0.0)",
)
replace(
    "            let musicBandWidth = max(0.0, backgroundFrame.width - stripLeft - stripRight)",
    """            let musicAvailableWidth = max(0.0, backgroundFrame.width - stripLeft - stripRight)
            let treePillWidth: CGFloat = glassgramShowsTreePill ? min(136.0, musicAvailableWidth * 0.42) : 0.0
            let controlsSpacing: CGFloat = glassgramHasTree ? 40.0 : 6.0
            let musicBandWidth = glassgramShowsTreePill ? min(176.0, max(1.0, musicAvailableWidth - treePillWidth - controlsSpacing - 12.0)) : musicAvailableWidth
            let musicOriginX = glassgramShowsTreePill ? stripLeft + (musicAvailableWidth - musicBandWidth - treePillWidth - controlsSpacing) * 0.5 : stripLeft""",
)
replace(
    'component: AnyComponent(BundleIconComponent(name: "Item List/InlineTextRightArrow", tintColor: stripSecondaryColor))',
    '''component: AnyComponent(BundleIconComponent(name: "Item List/InlineTextRightArrow", tintColor: glassgramShowsTreePill && glassgramHasTree ? .clear : stripSecondaryColor))''',
)
replace(
    "maxWidth: max(1.0, musicBandWidth - 96.0)",
    "maxWidth: max(1.0, musicBandWidth - (glassgramShowsTreePill ? 44.0 : 96.0))",
)
replace(
    "let musicFrame = CGRect(origin: CGPoint(x: stripLeft, y: (apparentBackgroundHeight - backgroundHeight)",
    "let musicFrame = CGRect(origin: CGPoint(x: musicOriginX, y: (apparentBackgroundHeight - backgroundHeight)",
)
replace(
    "                    self.regularContentNode.accessibilityTrailingView = musicView",
    """                    self.regularContentNode.accessibilityTrailingView = musicView
                    if glassgramShowsTreePill {
                        let pillColor = isOverlay ? UIColor.white : presentationData.theme.list.itemAccentColor
                        musicView.backgroundColor = pillColor.withAlphaComponent(0.17)
                        musicView.layer.cornerRadius = musicHeight * 0.5
                        musicView.layer.masksToBounds = true
                        let editPill = self.glassgramTreeEditPill
                        if editPill.superview == nil { self.regularContentNode.view.addSubview(editPill) }
                        let isRussian = presentationData.strings.baseLanguageCode.hasPrefix("ru")
                        editPill.setTitle(self.glassgramTreePreview.isHidden ? (isRussian ? "🎄 Украсить ёлку" : "🎄 Decorate Tree") : (isRussian ? "Изменить ёлку" : "Edit Tree"), for: .normal)
                        editPill.setTitleColor(pillColor, for: .normal)
                        editPill.backgroundColor = pillColor.withAlphaComponent(0.17)
                        editPill.layer.borderColor = pillColor.withAlphaComponent(0.24).cgColor
                        editPill.alpha = backgroundBannerAlpha
                        musicTransition.updateFrame(view: editPill, frame: CGRect(x: musicFrame.maxX + 6.0, y: musicFrame.minY, width: treePillWidth, height: musicHeight))
                        if glassgramHasTree {
                            let hidePill = self.glassgramTreeHidePill
                            if hidePill.superview == nil { self.regularContentNode.view.addSubview(hidePill) }
                            hidePill.tintColor = pillColor
                            hidePill.backgroundColor = pillColor.withAlphaComponent(0.17)
                            hidePill.accessibilityLabel = isRussian ? "Скрыть ёлку" : "Hide Tree"
                            hidePill.alpha = backgroundBannerAlpha
                            musicTransition.updateFrame(view: hidePill, frame: CGRect(x: musicFrame.maxX + treePillWidth + 12.0, y: musicFrame.minY, width: musicHeight, height: musicHeight))
                            let icon = self.glassgramTreePlaybackIcon
                            if icon.superview !== musicView {
                                icon.contentMode = .center
                                icon.isUserInteractionEnabled = false
                                musicView.addSubview(icon)
                            }
                            icon.tintColor = pillColor
                            icon.frame = CGRect(x: musicFrame.width - 22.0, y: 0.0, width: 18.0, height: musicFrame.height)
                            self.glassgramUpdatePlaybackIcon(isPlaying: self.glassgramTreePreview.isMusicPlaying)
                            self.glassgramTreePreview.musicPlaybackChanged = { [weak self] isPlaying in
                                self?.glassgramUpdatePlaybackIcon(isPlaying: isPlaying)
                            }
                        }
                    } else {
                        musicView.backgroundColor = .clear
                        musicView.layer.cornerRadius = 0
                        musicView.layer.masksToBounds = false
                    }""",
)
replace(
    "        if let musicView = self.music?.view, let result = musicView.hitTest",
    """        let editPill = self.glassgramTreeEditPill
        if !editPill.isHidden, let result = editPill.hitTest(self.view.convert(point, to: editPill), with: event) {
            return result
        }
        let hidePill = self.glassgramTreeHidePill
        if !hidePill.isHidden, let result = hidePill.hitTest(self.view.convert(point, to: hidePill), with: event) {
            return result
        }
        if let musicView = self.music?.view, let result = musicView.hitTest""",
)
source.write_text(text, encoding="utf-8", newline="\n")

source = sources.parent / "BUILD"
text = source.read_text(encoding="utf-8")
replace(
    '        "//submodules/AccountContext",',
    '''        "//submodules/AccountContext",
        "//submodules/AnimatedStickerNode",
        "//submodules/AudioFeatureExtraction",
        "//submodules/TelegramAnimatedStickerNode",
        "//submodules/TelegramUI/Components/PeerInfo/ProfileMusicAnalysis",''',
)
source.write_text(text, encoding="utf-8", newline="\n")
