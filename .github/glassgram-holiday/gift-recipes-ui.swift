import UIKit
import AccountContext
import GZip
import EmojiTextAttachmentView
import SwiftSignalKit
import TelegramCore
import TextFormat
import UniformTypeIdentifiers

final class GlassgramGiftRecipesController: UITableViewController {
    private let context: AccountContext
    private var recipes: [GlassgramGiftRecipe] = []

    init(context: AccountContext) {
        self.context = context
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Рецепты подарков"
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(self.add))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.reload()
    }

    private func reload() {
        self.recipes = GlassgramGiftRecipe.recipes(accountId: self.context.account.peerId)
        self.tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.recipes.count }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "Рецепты хранятся на этом iPhone. Чтобы применить рецепт, добавь подарок в коллекцию в профиле. Для крафта каталог предложит добавить нужное число экземпляров."
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let recipe = self.recipes[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = recipe.modelName
        let label = recipe.kind == .collectibleCraft ? "Крафт коллекционных" : "Крафт обычных"
        cell.detailTextLabel?.text = recipe.isCraft ? "\(recipe.giftName) (\(recipe.count)) · \(label)" : "\(recipe.giftName) · Улучшение"
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let recipe = self.recipes[indexPath.row]
        self.open(kind: recipe.kind, giftId: recipe.giftId, giftName: recipe.giftName, existing: recipe)
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        let recipe = self.recipes[indexPath.row]
        if GlassgramGiftRecipe.set(nil, kind: recipe.kind, giftId: recipe.giftId, accountId: self.context.account.peerId) { self.reload() }
    }

    @objc private func add() {
        let menu = UIAlertController(title: "Новый рецепт", message: nil, preferredStyle: .alert)
        for (title, kind) in [("Улучшение", GlassgramGiftRecipe.Kind.upgrade), ("Крафт обычных", .craft), ("Крафт коллекционных", .collectibleCraft)] {
            menu.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                let picker = GlassgramRecipeGiftPicker(context: self.context, kind: kind) { [weak self] gift in
                    guard let self else { return }
                    let existing = GlassgramGiftRecipe.recipe(kind, giftId: gift.id, accountId: self.context.account.peerId)
                    self.open(kind: kind, giftId: gift.id, giftName: gift.title, existing: existing)
                }
                self.navigationController?.pushViewController(picker, animated: true)
            })
        }
        menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(menu, animated: true)
    }

    private func open(kind: GlassgramGiftRecipe.Kind, giftId: Int64, giftName: String, existing: GlassgramGiftRecipe?) {
        let editor = GlassgramRecipeEditor(context: self.context, kind: kind, giftId: giftId, giftName: giftName, existing: existing)
        self.navigationController?.pushViewController(editor, animated: true)
    }
}

private final class GlassgramRecipeGiftPicker: UITableViewController, UISearchResultsUpdating {
    struct Gift {
        let id: Int64
        var title: String
        let detail: String
        let file: TelegramMediaFile?
        let source: StarGift.Gift?

        init(_ gift: StarGift.Gift) {
            self.id = gift.id
            self.title = GlassgramLocalStarGiftStore.displayName(gift) ?? "Подарок за звёзды"
            self.detail = "\(gift.price) ⭐"
            self.file = gift.file
            self.source = gift
        }

        init(_ gift: StarGift.UniqueGift) {
            self.id = gift.giftId
            self.title = gift.title
            self.detail = "Коллекция"
            self.file = gift.attributes.compactMap { attribute -> TelegramMediaFile? in
                if case let .model(_, file, _, _) = attribute { return file }
                return nil
            }.first
            self.source = nil
        }
    }

    private final class GiftCell: UITableViewCell {
        private static let imageSpace = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { _ in }
        private var sticker: InlineStickerItemLayer?
        private var titleRequest: Disposable?

        deinit { self.titleRequest?.dispose() }

        func configure(_ gift: Gift, context: AccountContext) {
            self.textLabel?.text = gift.title
            self.detailTextLabel?.text = gift.detail
            if let source = gift.source {
                self.titleRequest = (GlassgramLocalStarGiftStore.collectibleName(source, account: context.account)
                |> deliverOnMainQueue).start(next: { [weak self] title in
                    if let title { self?.textLabel?.text = title }
                })
            }
            guard let file = gift.file else { return }
            self.imageView?.image = Self.imageSpace
            let layer = InlineStickerItemLayer(
                context: context, userLocation: .other, attemptSynchronousLoad: true,
                emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
                file: file, cache: context.animationCache, renderer: context.animationRenderer,
                placeholderColor: .clear, pointSize: CGSize(width: 40, height: 40)
            )
            self.imageView?.layer.addSublayer(layer)
            self.sticker = layer
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            self.sticker?.frame = self.imageView?.bounds ?? .zero
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            self.sticker?.isVisibleForAnimations = self.window != nil
        }
    }

    private let context: AccountContext
    private let kind: GlassgramGiftRecipe.Kind
    private let select: (Gift) -> Void
    private let subscriptions = DisposableSet()
    private var gifts: [Gift] = []
    private var shown: [Gift] = []
    private let search = UISearchController(searchResultsController: nil)

    init(context: AccountContext, kind: GlassgramGiftRecipe.Kind, select: @escaping (Gift) -> Void) {
        self.context = context
        self.kind = kind
        self.select = select
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.subscriptions.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Исходный подарок"
        self.search.searchResultsUpdater = self
        self.search.obscuresBackgroundDuringPresentation = false
        self.search.searchBar.placeholder = "Название или цена"
        self.navigationItem.searchController = self.search
        self.definesPresentationContext = true
        let accountId = self.context.account.peerId
        if self.kind == .collectibleCraft {
            let key = GlassgramLocalStarGiftStore.collectionKey(peerId: accountId, accountId: accountId)
            let gifts = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([StarGift.UniqueGift].self, from: $0) } ?? []
            self.setGifts(gifts.filter { !$0.slug.hasPrefix("glassgram-seasonal-") && !$0.slug.hasPrefix("glassgram-outfit-") }.map { Gift($0) })
            return
        }
        let local = GlassgramLocalStarGiftStore.gifts(peerId: accountId, accountId: accountId).map { Gift($0) }
        let archive = [
            GlassgramLocalStarGiftStore.archivedAngelBear(account: self.context.account),
            GlassgramLocalStarGiftStore.archivedIceCreamSundae(account: self.context.account)
        ].compactMap { $0 }.map { Gift($0) }
        self.setGifts(local + archive)
        self.updateSearchResults(for: self.search)
        self.subscriptions.add((self.context.engine.payments.cachedStarGifts() |> deliverOnMainQueue).start(next: { [weak self] items in
            guard let self, let items else { return }
            let catalog = items.compactMap { item -> Gift? in
                if case let .generic(gift) = item,
                   gift.id != GlassgramLocalStarGiftStore.telegramAngelBearId || !archive.contains(where: { $0.id == GlassgramLocalStarGiftStore.angelBearId }) { return Gift(gift) }
                return nil
            }
            self.setGifts(local + catalog + archive)
        }))
        self.subscriptions.add(self.context.engine.payments.keepStarGiftsUpdated().start())
    }

    private func setGifts(_ gifts: [Gift]) {
        var seen = Set<Int64>()
        self.gifts = gifts.filter { seen.insert($0.id).inserted }
        self.updateSearchResults(for: self.search)
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        self.kind == .collectibleCraft ? "Здесь коллекции из твоих локальных подарков. Если нужной нет, сначала добавь подарок в профиль." : nil
    }

    func updateSearchResults(for searchController: UISearchController) {
        let query = searchController.searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.shown = self.gifts.filter { gift in
            query.isEmpty || ("\(gift.title) \(gift.detail)").localizedCaseInsensitiveContains(query)
        }
        self.tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.shown.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = GiftCell(style: .subtitle, reuseIdentifier: nil)
        cell.configure(self.shown[indexPath.row], context: self.context)
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        var gift = self.shown[indexPath.row]
        if let title = tableView.cellForRow(at: indexPath)?.textLabel?.text { gift.title = title }
        self.search.isActive = false
        self.select(gift)
    }
}

private final class GlassgramRecipeEditor: UITableViewController, UIDocumentPickerDelegate {
    private let context: AccountContext
    private let kind: GlassgramGiftRecipe.Kind
    private let giftId: Int64
    private let giftName: String
    private var count: Int
    private var model: String
    private var customGiftTitle: String
    private var backdrop: String
    private var color: Int32
    private var telegramBackdrop: StarGift.UniqueGift.Attribute?
    private var telegramPattern: StarGift.UniqueGift.Attribute?
    private lazy var appearanceCatalogue = GlassgramRecipeAttributeCatalogue(context: self.context, preferredGiftId: self.giftId)
    private var pattern: GlassgramGiftRecipe.Pattern
    private var sticker: Data?
    private var rows: [(String, String)] {
        [("Название модели", self.model), ("Фон", self.backdrop), ("Узор", self.telegramPattern.map { GlassgramRecipeAttributeCatalogue.name($0) } ?? self.pattern.rawValue), ("Стикер результата", self.sticker == nil ? "Выбрать" : "Загружен")] + (self.kind != .upgrade ? [("Количество подарков", String(self.count))] : []) + [("Название подарка", self.customGiftTitle)]
    }

    init(context: AccountContext, kind: GlassgramGiftRecipe.Kind, giftId: Int64, giftName: String, existing: GlassgramGiftRecipe?) {
        self.context = context
        self.kind = kind
        self.giftId = giftId
        self.giftName = giftName
        self.count = existing?.count ?? (kind == .upgrade ? 1 : 4)
        self.model = existing?.modelName ?? ""
        self.customGiftTitle = existing?.customGiftTitle ?? giftName
        self.backdrop = existing?.backdropName ?? "Black"
        self.color = existing?.backdropColor ?? 0x191919
        self.telegramBackdrop = existing?.telegramBackdrop
        self.telegramPattern = existing?.telegramPattern
        self.pattern = existing?.pattern ?? .spark
        self.sticker = existing?.sticker
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = self.kind == .upgrade ? "Улучшение" : "Крафт"
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .save, target: self, action: #selector(self.save))
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { self.giftName }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.rows.count }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        let (title, value) = self.rows[indexPath.row]
        cell.textLabel?.text = title
        cell.detailTextLabel?.text = value
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row == self.rows.count - 1 {
            self.textField("Название подарка", value: self.customGiftTitle) { [weak self] in self?.customGiftTitle = $0 }
            return
        }
        switch indexPath.row {
        case 0: self.textField("Название модели", value: self.model) { [weak self] in self?.model = $0 }
        case 1: self.chooseAppearance(backdrop: true)
        case 2: self.chooseAppearance(backdrop: false)
        case 3: self.chooseSticker()
        case 4: self.choose("Количество подарков", options: (1...4).map { (String($0), $0) }) { [weak self] in self?.count = $0 }
        default: break
        }
    }

    private func chooseAppearance(backdrop: Bool) {
        let picker = GlassgramRecipeAttributePicker(
            context: self.context, catalogue: self.appearanceCatalogue, backdrop: backdrop,
            selected: backdrop ? self.telegramBackdrop : self.telegramPattern
        ) { [weak self] attribute in
            guard let self else { return }
            switch attribute {
            case let .backdrop(name, _, color, _, _, _, _):
                self.backdrop = name
                self.color = color
                self.telegramBackdrop = attribute
            case .pattern:
                self.telegramPattern = attribute
            default:
                return
            }
            self.tableView.reloadData()
        }
        self.navigationController?.pushViewController(picker, animated: true)
    }

    private func chooseSticker() {
        let alert = UIAlertController(title: "Стикер результата", message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Из набора Telegram", style: .default) { [weak self] _ in
            guard let self else { return }
            let picker = GlassgramRecipePackList(context: self.context, selection: .recipe { [weak self] data in
                guard let self else { return }
                self.sticker = data
                self.tableView.reloadData()
                self.navigationController?.popToViewController(self, animated: true)
            })
            self.navigationController?.pushViewController(picker, animated: true)
        })
        alert.addAction(UIAlertAction(title: "Из Файлов (.tgs)", style: .default) { [weak self] _ in
            guard let self else { return }
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
            picker.delegate = self
            self.present(picker, animated: true)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(alert, animated: true)
    }

    private func choose<Value>(_ title: String, options: [(String, Value)], update: @escaping (Value) -> Void) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        for (name, value) in options {
            alert.addAction(UIAlertAction(title: name, style: .default) { [weak self] _ in update(value); self?.tableView.reloadData() })
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(alert, animated: true)
    }

    private func textField(_ title: String, value: String, update: @escaping (String) -> Void) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addTextField { $0.text = value }
        alert.addAction(UIAlertAction(title: "Готово", style: .default) { [weak self, weak alert] _ in
            guard let value = alert?.textFields?.first?.text else { return }
            update(String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64)))
            self?.tableView.reloadData()
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(alert, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, url.pathExtension.lowercased() == "tgs",
              let handle = try? FileHandle(forReadingFrom: url) else { self.notice("Выбери файл стикера .tgs."); return }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 256_001), glassgramIsRecipeSticker(data) else {
            self.notice("Этот файл не похож на анимированный стикер Telegram.")
            return
        }
        self.sticker = data
        self.tableView.reloadData()
    }

    @objc private func save() {
        guard !self.model.isEmpty, !self.backdrop.isEmpty,
              let sticker = self.sticker else { self.notice("Введи название модели и выбери стикер."); return }
        var recipe = GlassgramGiftRecipe(kind: self.kind, giftId: self.giftId, giftName: self.giftName, count: self.count, modelName: self.model, backdropName: self.backdrop, backdropColor: self.color, pattern: self.pattern, sticker: sticker)
        let title = self.customGiftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.customGiftTitle = title.isEmpty ? nil : title
        recipe.telegramBackdrop = self.telegramBackdrop
        recipe.telegramPattern = self.telegramPattern
        guard GlassgramGiftRecipe.set(recipe, kind: self.kind, giftId: self.giftId, accountId: self.context.account.peerId) else { self.notice("Не удалось сохранить рецепт."); return }
        if let navigation = self.navigationController, let list = navigation.viewControllers.first(where: { $0 is GlassgramGiftRecipesController }) {
            navigation.popToViewController(list, animated: true)
        }
    }

    private func notice(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }
}

private func glassgramIsRecipeSticker(_ data: Data) -> Bool {
    guard data.count <= 256_000, let json = TGGUnzipData(data, 5 * 1024 * 1024),
          let animation = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any],
          animation["layers"] is [Any], let width = animation["w"] as? Int, let height = animation["h"] as? Int,
          (1...512).contains(width), (1...512).contains(height),
          let start = animation["ip"] as? Double, let end = animation["op"] as? Double else { return false }
    return end > start && end - start <= 600
}

private enum GlassgramPackSelection {
    case recipe((Data) -> Void)
    case anySticker((GlassgramGiftAppearance.Sticker) -> Void)

    func supports(_ mimeType: String) -> Bool {
        if mimeType == "application/x-tgsticker" { return true }
        if case .anySticker = self { return mimeType == "video/webm" || mimeType == "image/webp" }
        return false
    }

    var emptyMessage: String {
        switch self {
        case .recipe: return "В наборе нет анимированных стикеров .tgs."
        case .anySticker: return "В наборе нет поддерживаемых стикеров."
        }
    }

    func apply(_ data: Data, mimeType: String) -> Bool {
        switch self {
        case let .recipe(callback):
            guard glassgramIsRecipeSticker(data) else { return false }
            callback(data)
        case let .anySticker(callback):
            guard !data.isEmpty, data.count <= 512_000 else { return false }
            if mimeType == "image/webp", UIImage(data: data) == nil { return false }
            callback(GlassgramGiftAppearance.Sticker(mimeType: mimeType, data: data))
        }
        return true
    }
}

private final class GlassgramRecipePackList: UITableViewController {
    private let context: AccountContext
    private let selection: GlassgramPackSelection
    private var packs: [(title: String, reference: StickerPackReference)] = []
    private var packsDisposable: Disposable?

    init(context: AccountContext, selection: GlassgramPackSelection) {
        self.context = context
        self.selection = selection
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.packsDisposable?.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Наборы Telegram"
        self.packsDisposable = (self.context.engine.stickers.glassgramRecipePacks()
        |> deliverOnMainQueue).start(next: { [weak self] packs in
            guard let self else { return }
            self.packs = packs
            self.tableView.reloadData()
        })
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? 1 : self.packs.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 1 && !self.packs.isEmpty ? "Установленные наборы" : nil }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = indexPath.section == 0 ? "Открыть набор по ссылке" : self.packs[indexPath.row].title
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            self.open(self.packs[indexPath.row].reference)
            return
        }
        let prompt = UIAlertController(title: "Ссылка на набор", message: "Подойдут ссылки t.me/addstickers и t.me/addemoji.", preferredStyle: .alert)
        prompt.addTextField { field in
            field.keyboardType = .URL
            field.autocapitalizationType = .none
            field.placeholder = "t.me/addstickers/…"
        }
        prompt.addAction(UIAlertAction(title: "Открыть", style: .default) { [weak self, weak prompt] _ in
            guard let self, let text = prompt?.textFields?.first?.text else { return }
            let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let url = URLComponents(string: input.contains("://") ? input : "https://" + input)
            let parts = url?.path.split(separator: "/").map(String.init) ?? []
            if url?.host?.lowercased() == "t.me", parts.count == 2, ["addstickers", "addemoji"].contains(parts[0]) {
                self.open(.name(parts[1]))
            } else if !input.isEmpty, input.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95 }) {
                self.open(.name(input))
            } else {
                let error = UIAlertController(title: "Проверь ссылку", message: "Нужна ссылка на набор или его короткое имя.", preferredStyle: .alert)
                error.addAction(UIAlertAction(title: "ОК", style: .default))
                self.present(error, animated: true)
            }
        })
        prompt.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(prompt, animated: true)
    }

    private func open(_ reference: StickerPackReference) {
        self.navigationController?.pushViewController(GlassgramRecipePackGrid(context: self.context, reference: reference, selection: self.selection), animated: true)
    }
}

private final class GlassgramRecipePackGrid: UICollectionViewController, UICollectionViewDelegateFlowLayout {
    private let context: AccountContext
    private let reference: StickerPackReference
    private let selection: GlassgramPackSelection
    private let pack = MetaDisposable()
    private let download = MetaDisposable()
    private var files: [TelegramMediaFile] = []
    private var loadingId: UUID?
    private let notice = UILabel()

    init(context: AccountContext, reference: StickerPackReference, selection: GlassgramPackSelection) {
        self.context = context
        self.reference = reference
        self.selection = selection
        super.init(collectionViewLayout: UICollectionViewFlowLayout())
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit {
        self.pack.dispose()
        self.download.dispose()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Стикеры"
        self.collectionView.backgroundColor = .systemGroupedBackground
        self.collectionView.contentInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        self.collectionView.register(GlassgramRecipeStickerCell.self, forCellWithReuseIdentifier: "sticker")
        self.notice.textAlignment = .center
        self.notice.numberOfLines = 0
        self.notice.textColor = .secondaryLabel
        self.notice.text = "Загружаю набор…"
        self.collectionView.backgroundView = self.notice
        self.pack.set((self.context.engine.stickers.loadedStickerPack(reference: self.reference, forceActualized: false)
        |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else { return }
            switch value {
            case .fetching:
                break
            case .none:
                self.notice.text = "Не удалось открыть набор."
            case let .result(info, items, _):
                self.title = info.title
                self.files = items.map { $0.file._parse() }.filter { self.selection.supports($0.mimeType) }
                self.notice.text = self.selection.emptyMessage
                self.notice.isHidden = !self.files.isEmpty
                self.collectionView.reloadData()
            }
        }))
    }

    override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { self.files.count }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let side = max(40, floor((collectionView.bounds.width - 54) / 4))
        return CGSize(width: side, height: side)
    }

    override func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "sticker", for: indexPath) as! GlassgramRecipeStickerCell
        cell.configure(file: self.files[indexPath.item], context: self.context)
        return cell
    }

    override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard self.loadingId == nil else { return }
        let file = self.files[indexPath.item]
        let requestId = UUID()
        self.loadingId = requestId
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.startAnimating()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        let account = self.context.account
        let downloads = DisposableSet()
        self.download.set(downloads)
        downloads.add(freeMediaFileResourceInteractiveFetched(
            account: account, userLocation: .other, fileReference: .stickerPack(stickerPack: self.reference, media: file), resource: file.resource
        ).start())
        downloads.add((GlassgramLocalStarGiftStore.heartAnimationData(account: account, file: file)
        |> deliverOnMainQueue).start(next: { [weak self] data in
            guard let self, self.loadingId == requestId else { return }
            self.finishDownload()
            guard let data, self.selection.apply(data, mimeType: file.mimeType) else {
                self.showError("Этот стикер не удалось прочитать.")
                return
            }
        }))
        Queue.mainQueue().after(22) { [weak self] in
            guard let self, self.loadingId == requestId else { return }
            self.finishDownload()
            self.showError("Стикер не загрузился. Нажми на него ещё раз.")
        }
    }

    private func finishDownload() {
        self.loadingId = nil
        self.navigationItem.rightBarButtonItem = nil
        self.download.set(nil)
    }

    private func showError(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }
}

private final class GlassgramRecipeStickerCell: UICollectionViewCell {
    private var sticker: InlineStickerItemLayer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.backgroundColor = .secondarySystemGroupedBackground
        self.contentView.layer.cornerRadius = 13
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(file: TelegramMediaFile, context: AccountContext) {
        self.sticker?.removeFromSuperlayer()
        let layer = InlineStickerItemLayer(
            context: context, userLocation: .other, attemptSynchronousLoad: true,
            emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
            file: file, cache: context.animationCache, renderer: context.animationRenderer,
            placeholderColor: .clear, pointSize: CGSize(width: 80, height: 80)
        )
        self.sticker = layer
        self.contentView.layer.addSublayer(layer)
        layer.isVisibleForAnimations = self.window != nil
        self.accessibilityLabel = TelegramMediaFile.Accessor(file).stickerDisplayText ?? "Стикер"
        self.setNeedsLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.sticker?.isVisibleForAnimations = self.window != nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.sticker?.frame = self.contentView.bounds.insetBy(dx: 6, dy: 6)
    }
}

final class GlassgramGiftAppearanceController: UITableViewController {
    private let context: AccountContext
    private var accountId: Int64 { self.context.account.peerId.toInt64() }

    init(context: AccountContext) {
        self.context = context
        super.init(style: .insetGrouped)
        self.title = "Вид подарков за звёзды"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 { return 1 }
        return section == 1 ? GlassgramGiftAppearance.catalogue.count : 2
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        if indexPath.section == 0 {
            cell.textLabel?.text = "Дата и время визуальных подарков"
            cell.detailTextLabel?.text = GlassgramLocalStarGiftStore.visualGiftDate(accountId: self.context.account.peerId).map {
                DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .short)
            } ?? "Текущие"
            cell.accessoryType = .disclosureIndicator
            return cell
        }
        if indexPath.section == 2 {
            cell.textLabel?.text = indexPath.row == 0 ? "Сбросить все на обычные" : "Поставить новогодние на все"
            cell.textLabel?.textColor = .systemBlue
            return cell
        }

        let gift = GlassgramGiftAppearance.catalogue[indexPath.row]
        cell.textLabel?.text = "\(indexPath.row + 1). \(gift.name) · \(gift.price) ⭐"
        switch GlassgramGiftAppearance.style(giftId: gift.id, accountId: self.accountId) {
        case .original: cell.detailTextLabel?.text = "Обычный"
        case .winter: cell.detailTextLabel?.text = "Новогодний"
        case .sticker: cell.detailTextLabel?.text = "Стикер из Telegram"
        }
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            let screen = GlassgramGiftDateController(accountId: self.context.account.peerId) { [weak self] in self?.tableView.reloadData() }
            self.navigationController?.pushViewController(screen, animated: true)
            return
        }
        if indexPath.section == 2 {
            let winter = indexPath.row == 1
            let alert = UIAlertController(
                title: winter ? "Поставить новогодние модели?" : "Вернуть обычные подарки?",
                message: "Твои подмены на всех 11 позициях будут сброшены.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            alert.addAction(UIAlertAction(title: "Применить", style: .default) { [weak self] _ in
                guard let self else { return }
                GlassgramGiftAppearance.reset(accountId: self.accountId, winter: winter)
                self.tableView.reloadData()
            })
            self.present(alert, animated: true)
            return
        }

        let gift = GlassgramGiftAppearance.catalogue[indexPath.row]
        Self.presentOptions(from: self, context: self.context, giftId: gift.id, title: gift.name, showWinter: true) { [weak self] in
            self?.tableView.reloadData()
        }
    }

    static func presentBouquetPicker(from presenter: UIViewController, context: AccountContext) {
        self.presentOptions(from: presenter, context: context, giftId: GlassgramGiftAppearance.bouquetId, title: "Вместо букета", showWinter: false)
    }

    private static func presentOptions(
        from presenter: UIViewController, context: AccountContext, giftId: Int64, title: String, showWinter: Bool,
        didChange: @escaping () -> Void = {}
    ) {
        let accountId = context.account.peerId.toInt64()
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Выбрать стикер из Telegram", style: .default) { [weak presenter] _ in
            guard let presenter, let navigation = presenter.navigationController else { return }
            let picker = GlassgramRecipePackList(context: context, selection: .anySticker { [weak presenter] sticker in
                guard let presenter, GlassgramGiftAppearance.set(.sticker(sticker), giftId: giftId, accountId: accountId) else { return }
                didChange()
                presenter.navigationController?.popToViewController(presenter, animated: true)
            })
            navigation.pushViewController(picker, animated: true)
        })
        alert.addAction(UIAlertAction(title: "Вернуть обычный", style: .default) { _ in
            GlassgramGiftAppearance.set(.original, giftId: giftId, accountId: accountId)
            didChange()
        })
        if showWinter {
            alert.addAction(UIAlertAction(title: "Поставить новогодний", style: .default) { _ in
                GlassgramGiftAppearance.set(.winter, giftId: giftId, accountId: accountId)
                didChange()
            })
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        presenter.present(alert, animated: true)
    }
}

private final class GlassgramGiftDateController: UIViewController {
    private let accountId: EnginePeer.Id
    private let didChange: () -> Void
    private let day = UIDatePicker()
    private let time = UIDatePicker()

    init(accountId: EnginePeer.Id, didChange: @escaping () -> Void) {
        self.accountId = accountId
        self.didChange = didChange
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Дата и время"
        self.view.backgroundColor = .systemGroupedBackground
        let initial = GlassgramLocalStarGiftStore.visualGiftDate(accountId: self.accountId) ?? Date()
        self.day.datePickerMode = .date
        self.day.preferredDatePickerStyle = .wheels
        self.day.minimumDate = Date(timeIntervalSince1970: 0)
        self.day.maximumDate = Date(timeIntervalSince1970: TimeInterval(Int32.max))
        self.day.date = initial
        self.time.datePickerMode = .time
        self.time.preferredDatePickerStyle = .wheels
        self.time.date = initial
        let reset = UIButton(type: .system)
        reset.setTitle("Использовать текущие дату и время", for: .normal)
        reset.addTarget(self, action: #selector(self.reset), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [self.day, self.time, reset])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: self.view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.view.layoutMarginsGuide.trailingAnchor)
        ])
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .save, target: self, action: #selector(self.save))
    }

    @objc private func save() {
        let calendar = Calendar.current
        let time = calendar.dateComponents([.hour, .minute], from: self.time.date)
        guard let hour = time.hour, let minute = time.minute,
              let value = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: self.day.date) else { return }
        self.finish(min(value, Date(timeIntervalSince1970: TimeInterval(Int32.max))))
    }

    @objc private func reset() { self.finish(nil) }

    private func finish(_ date: Date?) {
        GlassgramLocalStarGiftStore.setVisualGiftDate(date, accountId: self.accountId)
        self.didChange()
        self.navigationController?.popViewController(animated: true)
    }
}

private final class GlassgramRecipeAttributeCatalogue {
    typealias Attribute = StarGift.UniqueGift.Attribute

    let updates = ValuePromise<[Attribute]>([])
    private let context: AccountContext
    private let preferredGiftId: Int64
    private let requests = DisposableSet()
    private var pending: ArraySlice<Int64> = []
    private var attributes: [Attribute] = []
    private var backdropIds = Set<Int32>()
    private var patternIds = Set<Int64>()
    private var started = false

    init(context: AccountContext, preferredGiftId: Int64) {
        self.context = context
        self.preferredGiftId = preferredGiftId
    }

    deinit { self.requests.dispose() }

    static func name(_ attribute: Attribute) -> String {
        switch attribute {
        case let .backdrop(name, _, _, _, _, _, _), let .pattern(name, _, _): return name
        default: return ""
        }
    }

    func load() {
        guard !self.started else { return }
        self.started = true
        self.merge([.backdrop(name: "Black", id: -915001, innerColor: 0x191919, outerColor: 0, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(10))])
        for option in GlassgramGiftRecipe.Pattern.allCases {
            guard let url = Bundle.main.url(forResource: option.resource, withExtension: "tgs"),
                  let bytes = try? Data(contentsOf: url) else { continue }
            let file = GlassgramLocalStarGiftStore.heartMedia(account: self.context.account, data: bytes, name: url.lastPathComponent, ext: "tgs", id: option.mediaId)
            self.merge([.pattern(name: option.rawValue, file: file, rarity: .permille(5))])
        }

        if self.preferredGiftId > 0 { self.fetch(self.preferredGiftId) }
        self.requests.add(self.context.engine.payments.keepStarGiftsUpdated().start())
        self.requests.add((self.context.engine.payments.cachedStarGifts()
        |> filter { $0 != nil }
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] items in
            guard let self, let items else { return }
            var seen: Set<Int64> = [self.preferredGiftId]
            self.pending = items.compactMap { item -> Int64? in
                guard case let .generic(gift) = item, gift.id > 0, seen.insert(gift.id).inserted else { return nil }
                return gift.id
            }[...]
            for _ in 0..<4 { self.fetchNext() }
        }))
    }

    private func fetchNext() {
        guard let id = self.pending.popFirst() else { return }
        self.fetch(id)
    }

    private func fetch(_ id: Int64) {
        self.requests.add((self.context.engine.payments.getStarGiftUpgradeAttributes(giftId: id)
        |> deliverOnMainQueue).start(next: { [weak self] attributes in
            if let attributes { self?.merge(attributes) }
        }, completed: { [weak self] in self?.fetchNext() }))
    }

    private func merge(_ attributes: [Attribute]) {
        let start = self.attributes.count
        for attribute in attributes {
            switch attribute {
            case let .backdrop(_, id, _, _, _, _, _):
                if self.backdropIds.insert(id).inserted { self.attributes.append(attribute) }
            case let .pattern(_, file, _):
                if self.patternIds.insert(file.fileId.id).inserted { self.attributes.append(attribute) }
            default:
                break
            }
        }
        if self.attributes.count != start {
            self.updates.set(self.attributes)
        }
    }
}

private final class GlassgramRecipeAttributePicker: UITableViewController, UISearchResultsUpdating {
    private typealias Attribute = StarGift.UniqueGift.Attribute
    private let context: AccountContext
    private let catalogue: GlassgramRecipeAttributeCatalogue
    private let backdrop: Bool
    private let selected: Attribute?
    private let onSelect: (Attribute) -> Void
    private let search = UISearchController(searchResultsController: nil)
    private var all: [Attribute] = []
    private var shown: [Attribute] = []
    private var subscription: Disposable?

    init(context: AccountContext, catalogue: GlassgramRecipeAttributeCatalogue, backdrop: Bool, selected: StarGift.UniqueGift.Attribute?, onSelect: @escaping (StarGift.UniqueGift.Attribute) -> Void) {
        self.context = context
        self.catalogue = catalogue
        self.backdrop = backdrop
        self.selected = selected
        self.onSelect = onSelect
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.subscription?.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = self.backdrop ? "Фоны" : "Узоры"
        self.tableView.rowHeight = 58
        self.tableView.register(GlassgramRecipeAttributeCell.self, forCellReuseIdentifier: "attribute")
        self.search.obscuresBackgroundDuringPresentation = false
        self.search.searchResultsUpdater = self
        self.search.searchBar.placeholder = "Название"
        self.navigationItem.searchController = self.search
        self.definesPresentationContext = true
        self.subscription = (self.catalogue.updates.get() |> deliverOnMainQueue).start(next: { [weak self] attributes in
            guard let self else { return }
            self.all = attributes.filter {
                self.backdrop ? $0.attributeType == .backdrop : $0.attributeType == .pattern
            }
            self.updateSearchResults(for: self.search)
        })
        self.catalogue.load()
    }

    func updateSearchResults(for searchController: UISearchController) {
        let query = searchController.searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.shown = self.all.filter { query.isEmpty || GlassgramRecipeAttributeCatalogue.name($0).localizedCaseInsensitiveContains(query) }
        self.tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.shown.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "attribute", for: indexPath) as! GlassgramRecipeAttributeCell
        let item = self.shown[indexPath.row]
        cell.configure(item, context: self.context)
        cell.accessoryType = item == self.selected ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        self.onSelect(self.shown[indexPath.row])
        self.search.isActive = false
        self.navigationController?.popViewController(animated: true)
    }
}

private final class GlassgramRecipeAttributeCell: UITableViewCell {
    private static let size = CGSize(width: 42, height: 42)
    private var sticker: InlineStickerItemLayer?

    func configure(_ attribute: StarGift.UniqueGift.Attribute, context: AccountContext) {
        self.sticker?.removeFromSuperlayer()
        self.sticker = nil
        self.textLabel?.text = GlassgramRecipeAttributeCatalogue.name(attribute)
        let renderer = UIGraphicsImageRenderer(size: Self.size)
        let rect = CGRect(origin: .zero, size: Self.size)
        if case let .backdrop(_, _, inner, outer, _, _, _) = attribute {
            self.imageView?.image = renderer.image { canvas in
                UIBezierPath(roundedRect: rect, cornerRadius: 9).addClip()
                let colors = [Self.color(inner).cgColor, Self.color(outer).cgColor]
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    canvas.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: 30, options: [.drawsAfterEndLocation])
                }
            }
        } else if case let .pattern(_, file, _) = attribute {
            self.imageView?.image = renderer.image { _ in
                UIColor.tertiarySystemFill.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 9).fill()
            }
            let sticker = InlineStickerItemLayer(
                context: context, userLocation: .other, attemptSynchronousLoad: true,
                emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
                file: file, cache: context.animationCache, renderer: context.animationRenderer,
                placeholderColor: .clear, pointSize: Self.size
            )
            self.imageView?.layer.addSublayer(sticker)
            self.sticker = sticker
            sticker.isVisibleForAnimations = self.window != nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.sticker?.frame = self.imageView?.bounds.insetBy(dx: 4, dy: 4) ?? .zero
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.sticker?.isVisibleForAnimations = self.window != nil
    }

    private static func color(_ rgb: Int32) -> UIColor {
        return UIColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
