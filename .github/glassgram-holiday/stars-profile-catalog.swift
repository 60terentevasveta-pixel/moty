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
    private var bears: [StarGift.UniqueGift] = []
    private var addedBears = Set<String>()
    private var collectionKey: String {
        GlassgramLocalStarGiftStore.collectionKey(peerId: self.peerId, accountId: self.context.account.peerId)
    }

    private func collection() -> [StarGift.UniqueGift]? {
        guard let data = UserDefaults.standard.data(forKey: self.collectionKey) else { return [] }
        return try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data)
    }

    private func loadBears() {
        let variants = [
            ("Patrick", "St. Patrick’s Bear"), ("Halloween", "Halloween Bear"),
            ("Santa", "Santa Hat Bear"), ("Valentine", "White Heart Bear")
        ]
        self.bears = variants.enumerated().compactMap { index, variant -> StarGift.UniqueGift? in
            guard let url = Bundle.main.url(forResource: "GlassgramBear" + variant.0, withExtension: "tgs"),
                  let data = try? Data(contentsOf: url) else { return nil }
            let id = -915100 - Int64(index)
            let file = GlassgramLocalStarGiftStore.heartMedia(account: self.context.account, data: data, name: url.lastPathComponent, ext: "tgs", id: id)
            return StarGift.UniqueGift(
                id: id, giftId: 5170233102089322756, title: variant.1,
                number: Int32(index + 1), slug: "glassgram-seasonal-" + variant.0, owner: nil,
                attributes: [.model(name: variant.1, file: file, rarity: .permille(220), crafted: false)],
                availability: .init(issued: 4, total: 4), giftAddress: nil, resellAmounts: nil,
                resellForTonOnly: false, releasedBy: nil, valueAmount: nil, valueCurrency: nil,
                valueUsdAmount: nil, flags: [], themePeerId: nil, peerColor: nil,
                hostPeerId: nil, minOfferStars: nil, craftChancePermille: 220
            )
        }
        self.addedBears = Set((self.collection() ?? []).map { $0.slug })
    }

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
        self.loadBears()
        let archivedSundae = GlassgramLocalStarGiftStore.archivedIceCreamSundae(account: self.context.account)
        let angelBear = GlassgramLocalStarGiftStore.archivedAngelBear(account: self.context.account)
        self.gifts = [angelBear, archivedSundae].compactMap { $0 }
        self.tableView.backgroundView = self.bears.isEmpty && self.gifts.isEmpty ? empty : nil
        self.subscriptions.add((self.context.engine.payments.cachedStarGifts()
        |> deliverOnMainQueue).start(next: { [weak self] gifts in
            guard let self, let gifts else { return }
            self.gifts = gifts.compactMap { item in
                if case let .generic(gift) = item, angelBear == nil || gift.id != GlassgramLocalStarGiftStore.telegramAngelBearId { return gift }
                return nil
            }
            if let archivedSundae, !self.gifts.contains(where: GlassgramLocalStarGiftStore.isIceCreamSundae) {
                self.gifts.insert(archivedSundae, at: 0)
            }
            if let angelBear, !self.gifts.contains(where: { $0.id == angelBear.id }) {
                self.gifts.insert(angelBear, at: 0)
            }
            empty.text = "В каталоге пока нет подарков"
            self.tableView.backgroundView = self.gifts.isEmpty && self.bears.isEmpty ? empty : nil
            self.tableView.reloadData()
        }))
        self.subscriptions.add(self.context.engine.payments.keepStarGiftsUpdated().start())
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.bears.count + self.gifts.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "starGift", for: indexPath) as! GlassgramStarsCatalogCell
        if indexPath.row < self.bears.count {
            let bear = self.bears[indexPath.row]
            cell.textLabel?.text = bear.title
            cell.detailTextLabel?.text = "50 ⭐"
            cell.accessoryType = self.addedBears.contains(bear.slug) ? .checkmark : .none
            if case let .model(_, file, _, _) = bear.attributes.first {
                cell.displayAnimation(file, context: self.context)
            }
            return cell
        }
        let gift = self.gifts[indexPath.row - self.bears.count]
        let added = GlassgramLocalStarGiftStore.gifts(peerId: self.peerId, accountId: self.context.account.peerId).contains { $0.id == gift.id }
        cell.configure(gift, context: self.context, added: added)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row < self.bears.count {
            let bear = self.bears[indexPath.row]
            guard let current = self.collection(), !current.contains(where: { $0.slug == bear.slug }),
                  let data = try? JSONEncoder().encode([bear] + current) else { return }
            UserDefaults.standard.set(data, forKey: self.collectionKey)
            self.addedBears.insert(bear.slug)
            tableView.reloadRows(at: [indexPath], with: .none)
            NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
            return
        }
        let gift = self.gifts[indexPath.row - self.bears.count]
        let custom = GlassgramGiftRecipe.recipe(.craft, giftId: gift.id, accountId: self.context.account.peerId)
        if let recipe = custom, !GlassgramLocalStarGiftStore.isIceCreamSundae(gift), !GlassgramLocalStarGiftStore.isRegularBear(gift), !GlassgramLocalStarGiftStore.isChampagne(gift) {
            let menu = UIAlertController(title: recipe.giftName, message: nil, preferredStyle: .alert)
            menu.addAction(UIAlertAction(title: "Добавить подарок", style: .default) { [weak self] _ in
                guard let self else { return }
                if GlassgramLocalStarGiftStore.add(gift, peerId: self.peerId, accountId: self.context.account.peerId) { self.tableView.reloadData() }
            })
            menu.addAction(self.recipeAction(recipe, gift: gift))
            menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            self.present(menu, animated: true)
            return
        }
        if GlassgramLocalStarGiftStore.isIceCreamSundae(gift) {
            let menu = UIAlertController(title: "Ice Cream Sundae", message: nil, preferredStyle: .alert)
            menu.addAction(UIAlertAction(title: "Добавить для улучшения", style: .default) { [weak self] _ in
                guard let self else { return }
                if GlassgramLocalStarGiftStore.add(gift, peerId: self.peerId, accountId: self.context.account.peerId) {
                    self.tableView.reloadData()
                }
            })
            menu.addAction(UIAlertAction(title: "Добавить 4 мороженых для крафта", style: .default) { [weak self] _ in
                self?.addCraftIngredients(gift, title: "Ice Cream Sundae", prefix: GlassgramLocalStarGiftStore.sundaeIngredientPrefix, idBase: -915380)
            })
            if let custom { menu.addAction(self.recipeAction(custom, gift: gift)) }
            menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            self.present(menu, animated: true)
            return
        }
        if GlassgramLocalStarGiftStore.isRegularBear(gift) {
            let menu = UIAlertController(title: "Мишка за 15 звёзд", message: nil, preferredStyle: .alert)
            menu.addAction(UIAlertAction(title: "Добавить одного мишку", style: .default) { [weak self] _ in
                guard let self else { return }
                if GlassgramLocalStarGiftStore.add(gift, peerId: self.peerId, accountId: self.context.account.peerId) {
                    self.tableView.reloadData()
                }
            })
            menu.addAction(UIAlertAction(title: "Добавить 4 мишек для крафта", style: .default) { [weak self] _ in
                self?.addCraftIngredients(gift, title: "Мишка", prefix: GlassgramLocalStarGiftStore.winterBearIngredientPrefix, idBase: -915360)
            })
            if let custom { menu.addAction(self.recipeAction(custom, gift: gift)) }
            menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            self.present(menu, animated: true)
            return
        }
        if GlassgramLocalStarGiftStore.isChampagne(gift) {
            let menu = UIAlertController(title: "Шампанское", message: nil, preferredStyle: .alert)
            menu.addAction(UIAlertAction(title: "Добавить для улучшения", style: .default) { [weak self] _ in
                guard let self else { return }
                if GlassgramLocalStarGiftStore.add(gift, peerId: self.peerId, accountId: self.context.account.peerId) {
                    self.tableView.reloadData()
                }
            })
            menu.addAction(UIAlertAction(title: "Добавить 4 бутылки для крафта", style: .default) { [weak self] _ in
                self?.addCraftIngredients(gift, title: "Champagne", prefix: "glassgram-seasonal-champagne-", idBase: -915300)
            })
            if let custom { menu.addAction(self.recipeAction(custom, gift: gift)) }
            menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            self.present(menu, animated: true)
            return
        }
        if GlassgramLocalStarGiftStore.add(gift, peerId: self.peerId, accountId: self.context.account.peerId) {
            tableView.reloadRows(at: [indexPath], with: .none)
        }
    }
    private func recipeAction(_ recipe: GlassgramGiftRecipe, gift: StarGift.Gift) -> UIAlertAction {
        return UIAlertAction(title: "Добавить для «\(recipe.modelName)» (\(recipe.count))", style: .default) { [weak self] _ in
            self?.addCraftIngredients(gift, title: recipe.displayGiftTitle, prefix: recipe.ingredientPrefix, idBase: recipe.mediaId - 16, count: recipe.count)
        }
    }

    private func addCraftIngredients(_ gift: StarGift.Gift, title: String, prefix: String, idBase: Int64, count: Int = 4) {
        guard let current = self.collection() else { return }
        let missing = (1...count).filter { index in
            !current.contains { $0.slug == prefix + String(index) }
        }
        let bottles = missing.map { index in
            StarGift.UniqueGift(
                id: idBase - Int64(index), giftId: gift.id, title: title,
                number: Int32(index), slug: prefix + String(index), owner: nil,
                attributes: [.model(name: title, file: gift.file, rarity: .rare, crafted: false)],
                availability: .init(issued: Int32(count), total: Int32(count)), giftAddress: nil, resellAmounts: nil,
                resellForTonOnly: false, releasedBy: gift.releasedBy, valueAmount: nil, valueCurrency: nil,
                valueUsdAmount: nil, flags: [], themePeerId: nil, peerColor: nil, hostPeerId: nil,
                minOfferStars: nil, craftChancePermille: 220
            )
        }
        guard !bottles.isEmpty, let data = try? JSONEncoder().encode(bottles + current) else { return }
        UserDefaults.standard.set(data, forKey: self.collectionKey)
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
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

    override func prepareForReuse() {
        super.prepareForReuse()
        self.titleRequest.set(nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.thumbnail.center = CGPoint(x: 33, y: self.contentView.bounds.midY)
    }

    private let titleRequest = MetaDisposable()
    deinit { self.titleRequest.dispose() }

    func configure(_ gift: StarGift.Gift, context: AccountContext, added: Bool) {
        self.textLabel?.text = GlassgramLocalStarGiftStore.displayName(gift) ?? "Подарок за звёзды"
        self.titleRequest.set((GlassgramLocalStarGiftStore.collectibleName(gift, account: context.account)
        |> deliverOnMainQueue).start(next: { [weak self] name in
            if let name { self?.textLabel?.text = name }
        }))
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
