import UIKit
import AccountContext
import ComponentFlow
import ProfileModel
import TelegramCore

final class GlassgramProfileTreeHeaderV2: UIView {
    let tree = GlassgramProfileTreeView(frame: .zero)
    private let controls = UIView()
    private let editButton = UIButton(type: .system)
    private let hideButton = UIButton(type: .system)
    private let addButton = UIButton(type: .system)
    private var ornaments: [GlassgramProfileTree.Ornament] = []
    private var peerId: EnginePeer.Id?
    private var storageKey: String?
    private var loadedKey: String?
    private(set) var hasTree = false
    private var canAddGifts = false
    var onEdit: ((EnginePeer.Id) -> Void)?
    var onAddGifts: ((EnginePeer.Id) -> Void)?
    var onChange: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isHidden = true
        self.tree.isUserInteractionEnabled = false
        self.addSubview(self.tree)
        self.addSubview(self.controls)
        self.editButton.addTarget(self, action: #selector(self.edit), for: .touchUpInside)
        self.hideButton.addTarget(self, action: #selector(self.hideTree), for: .touchUpInside)
        self.addButton.addTarget(self, action: #selector(self.addGifts), for: .touchUpInside)
        self.editButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        self.hideButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)), for: .normal)
        self.addButton.setImage(UIImage(systemName: "gift", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)), for: .normal)
        for button in [self.editButton, self.hideButton, self.addButton] {
            button.layer.cornerRadius = 12
            button.layer.borderWidth = 0.5
            self.controls.addSubview(button)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(self.reload), name: GlassgramProfileTree.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(context: AccountContext, peer: EnginePeer?, active: Bool) -> CGFloat {
        guard active, self.onEdit != nil, let peer else {
            self.isHidden = true
            self.tree.isHidden = true
            self.hasTree = false
            return 0
        }
        switch peer {
        case .user, .channel:
            break
        default:
            self.isHidden = true
            self.tree.isHidden = true
            self.hasTree = false
            return 0
        }
        self.peerId = peer.id
        let key = GlassgramProfileTree.key(peer.id, context: context)
        self.storageKey = key
        let enabled = GlassgramProfileTree.isEnabled
        self.editButton.isHidden = !enabled
        if case .user = peer {
            self.canAddGifts = !UserDefaults.standard.bool(forKey: GlassgramProfileTree.hideGiftButtonKey)
        } else {
            self.canAddGifts = false
        }
        self.addButton.isHidden = !self.canAddGifts
        if self.loadedKey != key {
            self.loadedKey = key
            self.ornaments = GlassgramProfileTree.ornaments(key: key)
        }
        self.hasTree = enabled && !self.ornaments.isEmpty && !GlassgramProfileTree.isHidden(key: key)
        self.tree.isHidden = !self.hasTree
        self.hideButton.isHidden = !self.hasTree
        if self.hasTree {
            self.tree.setPalette(GlassgramProfileTree.Palette(status: peer.emojiStatus))
            self.tree.update(self.ornaments, context: context)
        }
        self.isHidden = !(enabled || self.canAddGifts)
        if self.isHidden { return 0 }
        return (enabled ? 119 : 0) + (self.hasTree ? 30 : 0) + (self.canAddGifts ? (enabled ? 32 : 26) : 0)
    }

    func place(layout: ProfileHeaderLayout, tint: UIColor, isRussian: Bool, transition: ComponentTransition) {
        self.controls.isHidden = layout.glassgramTreeControlsFrame == nil
        if let frame = layout.glassgramTreeControlsFrame {
            transition.setFrame(view: self.controls, frame: frame)
            let editWidth = self.editButton.isHidden ? 0.0 : max(0, frame.width - (self.hasTree ? 30 : 0) - (self.canAddGifts ? 32 : 0))
            self.editButton.frame = CGRect(x: 0, y: 0, width: editWidth, height: frame.height)
            self.hideButton.frame = CGRect(x: editWidth + 6, y: 0, width: 24, height: frame.height)
            self.addButton.frame = CGRect(x: frame.width - 26, y: 0, width: 26, height: frame.height)
        }
        if let frame = layout.glassgramTreeFrame {
            transition.setFrame(view: self.tree, frame: frame)
        }
        let editTitle = self.hasTree ? (isRussian ? "Изменить ёлку" : "Edit Tree") : (isRussian ? "🎄 Украсить ёлку" : "🎄 Decorate Tree")
        self.editButton.setTitle(editTitle, for: .normal)
        self.hideButton.accessibilityLabel = isRussian ? "Скрыть ёлку" : "Hide Tree"
        self.addButton.accessibilityLabel = isRussian ? "Добавить подарки" : "Add Gifts"
        for button in [self.editButton, self.hideButton, self.addButton] {
            button.backgroundColor = tint.withAlphaComponent(0.14)
            button.layer.borderColor = tint.withAlphaComponent(0.23).cgColor
            button.tintColor = tint
            button.setTitleColor(tint, for: .normal)
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !self.isHidden, self.alpha > 0.05, !self.controls.isHidden else { return nil }
        let result = self.controls.hitTest(self.convert(point, to: self.controls), with: event)
        return result === self.controls ? nil : result
    }

    @objc private func edit() {
        if let peerId = self.peerId { self.onEdit?(peerId) }
    }

    @objc private func hideTree() {
        guard let storageKey = self.storageKey else { return }
        GlassgramProfileTree.setHidden(true, key: storageKey)
        NotificationCenter.default.post(name: GlassgramProfileTree.changed, object: nil)
    }

    @objc private func addGifts() {
        if let peerId = self.peerId { self.onAddGifts?(peerId) }
    }

    @objc private func reload() {
        self.loadedKey = nil
        self.onChange?()
    }
}
