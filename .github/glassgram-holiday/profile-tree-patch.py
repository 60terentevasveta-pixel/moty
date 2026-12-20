import shutil
import sys
from pathlib import Path

checkout, assets = map(Path, sys.argv[1:3])
sources = checkout / "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources"
shutil.copyfile(assets / "profile-tree.swift", sources / "GlassgramProfileTree.swift")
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
        button.layer.cornerRadius = 12.0
        button.addTarget(self, action: #selector(self.glassgramEditTree), for: .touchUpInside)
        return button
    }()
    private var glassgramObservesTree = false

    @objc private func glassgramEditTree() {
        guard GlassgramProfileTree.isEnabled, let controller = self.controller, let peer = self.data?.peer else { return }
        let editor = GlassgramProfileTreeEditor(context: self.context, peerId: peer.id, giftsContext: self.data?.profileGiftsContext)
        editor.profileTreeTarget = { [weak self] in
            guard let self else { return nil }
            self.view.layoutIfNeeded()
            return self.headerNode.glassgramTreePreview
        }
        let navigation = UINavigationController(rootViewController: editor)
        navigation.modalPresentationStyle = .overFullScreen
        navigation.modalTransitionStyle = .crossDissolve
        controller.present(navigation, animated: true)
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
        guard GlassgramProfileTree.isEnabled, !self.state.isEditing, let peer = self.data?.peer else {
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
        self.glassgramTreeButton.frame = CGRect(x: x, y: y + 8.0, width: width, height: 44.0)
        self.glassgramTreeButton.setTitle(ornaments.isEmpty ? "🎄 Украсить ёлку" : "🎄 Редактировать ёлку", for: .normal)
        self.glassgramTreeButton.backgroundColor = self.presentationData.theme.list.itemBlocksBackgroundColor
        self.glassgramTreeButton.setTitleColor(self.presentationData.theme.list.itemAccentColor, for: .normal)
        self.scrollNode.view.bringSubviewToFront(self.glassgramTreeButton)
        return 52.0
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

    func glassgramInvalidateTree() {
        self.glassgramTreeKey = nil
    }""",
)
replace(
    "        transition.updateFrameAdditive(node: self.avatarListNode, frame: CGRect(origin: apparentAvatarFrame.center, size: CGSize()))",
    """        transition.updateFrameAdditive(node: self.avatarListNode, frame: CGRect(origin: apparentAvatarFrame.center, size: CGSize()))
        let tree = self.glassgramTreePreview
        if GlassgramProfileTree.isEnabled, let peer, !self.isAvatarExpanded, !isMediaOnly, !state.isEditing, !isSearching, apparentAvatarFrame.width >= 44.0 {
            let key = GlassgramProfileTree.key(peer.id, context: self.context)
            if self.glassgramTreeKey != key {
                self.glassgramTreeKey = key
                self.glassgramTreeOrnaments = GlassgramProfileTree.ornaments(key: key)
            }
            tree.isHidden = self.glassgramTreeOrnaments.isEmpty
            if !tree.isHidden {
                if tree.superview == nil {
                    tree.isUserInteractionEnabled = false
                    self.regularContentNode.view.insertSubview(tree, aboveSubview: self.avatarClippingNode.view)
                }
                let side = min(145.0, apparentAvatarFrame.width * 1.30)
                let x = max(stripLeft + 8.0, apparentAvatarFrame.midX - side * 0.79)
                let y = max(statusBarHeight + 4.0, apparentAvatarFrame.maxY - side + 2.0)
                transition.updateFrame(view: tree, frame: CGRect(x: x, y: y, width: side, height: side))
                tree.update(self.glassgramTreeOrnaments, context: self.context)
                tree.followMusic(peerId: peer.id, context: self.context)
            }
        } else {
            tree.isHidden = true
        }""",
)
source.write_text(text, encoding="utf-8", newline="\n")

source = sources.parent / "BUILD"
text = source.read_text(encoding="utf-8")
replace(
    '        "//submodules/AccountContext",',
    '''        "//submodules/AccountContext",
        "//submodules/AudioFeatureExtraction",
        "//submodules/TelegramUI/Components/PeerInfo/ProfileMusicAnalysis",''',
)
source.write_text(text, encoding="utf-8", newline="\n")
