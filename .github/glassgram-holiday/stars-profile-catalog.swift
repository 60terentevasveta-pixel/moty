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
        self.displayAnimation(gift.file, context: context)
    }

    func displayAnimation(_ file: TelegramMediaFile, context: AccountContext) {
        self.model?.removeFromSuperlayer()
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


final class GlassgramBearPicker: UITableViewController {
    private let context: AccountContext
    private let key: String
    private let lookup = MetaDisposable()
    private var files: [TelegramMediaFile] = []
    private var added = Set<String>()

    init(context: AccountContext, key: String) {
        self.context = context
        self.key = key
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.lookup.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Мишки для Love bear"
        self.tableView.rowHeight = 68
        self.tableView.register(GlassgramStarsCatalogCell.self, forCellReuseIdentifier: "bear")
        if let gifts = self.collection() {
            self.added = Set(gifts.map { $0.slug }.filter { $0.hasPrefix("glassgram-bear-") })
        }
        let status = UILabel()
        status.textAlignment = .center
        status.text = "Загружаю PremiumGifts…"
        self.tableView.backgroundView = status
        self.lookup.set((self.context.engine.stickers.loadedStickerPack(reference: .premiumGifts, forceActualized: true)
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self else { return }
            switch result {
            case let .result(_, items, _):
                self.files = items.map { $0.file._parse() }
                status.text = "В наборе нет подарков"
                status.isHidden = !self.files.isEmpty
                self.tableView.reloadData()
            case .none:
                status.text = "Не удалось загрузить PremiumGifts"
            case .fetching:
                break
            }
        }))
    }

    private func collection() -> [StarGift.UniqueGift]? {
        guard let data = UserDefaults.standard.data(forKey: self.key) else { return [] }
        return try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data)
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return "Выбери мишек из PremiumGifts по картинке — в зелёной шляпе, с тыквой, в шапке Санты и с сердцем. Добавлено \(self.added.count) из 4"
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.files.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "bear", for: indexPath) as! GlassgramStarsCatalogCell
        let file = self.files[indexPath.row]
        cell.displayAnimation(file, context: self.context)
        let selected = self.added.contains("glassgram-bear-\(file.fileId.id)")
        cell.accessoryType = selected ? .checkmark : .none
        cell.textLabel?.text = selected ? "В профиле" : "Добавить в профиль"
        cell.detailTextLabel?.text = "PremiumGifts · №\(indexPath.row + 1)"
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let file = self.files[indexPath.row]
        let slug = "glassgram-bear-\(file.fileId.id)"
        guard let gifts = self.collection(), !gifts.contains(where: { $0.slug == slug }) else { return }
        guard self.added.count < 4 else {
            let alert = UIAlertController(title: "Уже выбрано четыре", message: "Чтобы заменить мишку, удали его свайпом в локальной коллекции.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "ОК", style: .default))
            self.present(alert, animated: true)
            return
        }
        let bear = StarGift.UniqueGift(
            id: -file.fileId.id, giftId: 5170233102089322756, title: "Love bear",
            number: Int32(indexPath.row + 1), slug: slug, owner: nil,
            attributes: [.model(name: "Bear", file: file, rarity: .permille(220), crafted: false)],
            availability: .init(issued: 4, total: 4), giftAddress: nil, resellAmounts: nil,
            resellForTonOnly: false, releasedBy: nil, valueAmount: nil, valueCurrency: nil,
            valueUsdAmount: nil, flags: [], themePeerId: nil, peerColor: nil,
            hostPeerId: nil, minOfferStars: nil, craftChancePermille: 220
        )
        guard let data = try? JSONEncoder().encode([bear] + gifts) else { return }
        UserDefaults.standard.set(data, forKey: self.key)
        self.added.insert(slug)
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        tableView.reloadData()
    }
}
