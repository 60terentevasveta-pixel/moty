import UIKit
import AccountContext
import EmojiTextAttachmentView
import SwiftSignalKit
import TelegramCore
import TextFormat

final class GlassgramStarsCatalogController: UITableViewController {
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private var gifts: [StarGift.Gift] = []
    private let subscriptions = DisposableSet()

    init(context: AccountContext, peerId: EnginePeer.Id) {
        self.context = context
        self.peerId = peerId
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { self.subscriptions.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Подарки за звёзды"
        self.tableView.rowHeight = 68
        self.tableView.register(GlassgramStarsCatalogCell.self, forCellReuseIdentifier: "starGift")
        let empty = UILabel()
        empty.text = "Загружаю каталог Telegram…"
        empty.textAlignment = .center
        empty.numberOfLines = 0
        self.tableView.backgroundView = empty
        self.subscriptions.add((self.context.engine.payments.cachedStarGifts()
        |> deliverOnMainQueue).start(next: { [weak self] gifts in
            guard let self, let gifts else { return }
            self.gifts = gifts.compactMap { item in
                if case let .generic(gift) = item { return gift }
                return nil
            }
            empty.text = "В каталоге пока нет подарков"
            self.tableView.backgroundView = self.gifts.isEmpty ? empty : nil
            self.tableView.reloadData()
        }))
        self.subscriptions.add(self.context.engine.payments.keepStarGiftsUpdated().start())
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.gifts.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "starGift", for: indexPath) as! GlassgramStarsCatalogCell
        let gift = self.gifts[indexPath.row]
        let added = GlassgramLocalStarGiftStore.gifts(peerId: self.peerId, accountId: self.context.account.peerId).contains { $0.id == gift.id }
        cell.configure(gift, context: self.context, added: added)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let gift = self.gifts[indexPath.row]
        if GlassgramLocalStarGiftStore.add(gift, peerId: self.peerId, accountId: self.context.account.peerId) {
            tableView.reloadRows(at: [indexPath], with: .none)
        }
    }
}

private final class GlassgramStarsCatalogCell: UITableViewCell {
    private var model: InlineStickerItemLayer?
    private let thumbnail = UIView(frame: CGRect(x: 0, y: 0, width: 52, height: 52))

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
        self.contentView.addSubview(self.thumbnail)
        self.indentationLevel = 5
        self.indentationWidth = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.thumbnail.center = CGPoint(x: 33, y: self.contentView.bounds.midY)
    }

    func configure(_ gift: StarGift.Gift, context: AccountContext, added: Bool) {
        self.textLabel?.text = gift.title ?? "\(gift.price) ⭐"
        let status = gift.soldOut != nil || gift.availability?.remains == 0 ? " · Распродан" : ""
        self.detailTextLabel?.text = "\(gift.price) ⭐" + status
        self.accessoryType = added ? .checkmark : .none
        self.model?.removeFromSuperlayer()
        let file = gift.file
        let model = InlineStickerItemLayer(
            context: context, userLocation: .other, attemptSynchronousLoad: true,
            emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
            file: file, cache: context.animationCache, renderer: context.animationRenderer,
            placeholderColor: .clear, pointSize: self.thumbnail.bounds.size
        )
        model.frame = self.thumbnail.bounds
        self.thumbnail.layer.addSublayer(model)
        model.isVisibleForAnimations = true
        self.model = model
    }
}
