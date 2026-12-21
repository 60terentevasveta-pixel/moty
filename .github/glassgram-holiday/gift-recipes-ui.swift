import UIKit
import AccountContext
import GZip
import EmojiTextAttachmentView
import Postbox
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
        let title: String
        let detail: String

        init(_ gift: StarGift.Gift) {
            self.id = gift.id
            self.title = gift.title ?? "\(gift.price) ⭐"
            self.detail = "\(gift.price) ⭐ · ID \(gift.id)"
        }

        init(_ gift: StarGift.UniqueGift) {
            self.id = gift.giftId
            self.title = gift.title
            self.detail = "Коллекция · ID \(gift.giftId)"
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
        let archive = GlassgramLocalStarGiftStore.archivedIceCreamSundae(account: self.context.account).map { [Gift($0)] } ?? []
        self.setGifts(local + archive)
        self.updateSearchResults(for: self.search)
        self.subscriptions.add((self.context.engine.payments.cachedStarGifts() |> deliverOnMainQueue).start(next: { [weak self] items in
            guard let self, let items else { return }
            let catalog = items.compactMap { item -> Gift? in
                if case let .generic(gift) = item { return Gift(gift) }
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
        let gift = self.shown[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = gift.title
        cell.detailTextLabel?.text = gift.detail
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let gift = self.shown[indexPath.row]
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
    private var backdrop: String
    private var color: String
    private var pattern: GlassgramGiftRecipe.Pattern
    private var sticker: Data?
    private var rows: [(String, String)] {
        [("Название модели", self.model), ("Фон", self.backdrop), ("Цвет фона", "#" + self.color), ("Узор", self.pattern.rawValue), ("Стикер результата", self.sticker == nil ? "Выбрать" : "Загружен")] + (self.kind != .upgrade ? [("Количество подарков", String(self.count))] : [])
    }

    init(context: AccountContext, kind: GlassgramGiftRecipe.Kind, giftId: Int64, giftName: String, existing: GlassgramGiftRecipe?) {
        self.context = context
        self.kind = kind
        self.giftId = giftId
        self.giftName = giftName
        self.count = existing?.count ?? (kind == .upgrade ? 1 : 4)
        self.model = existing?.modelName ?? ""
        self.backdrop = existing?.backdropName ?? "Black"
        self.color = String(format: "%06X", existing?.backdropColor ?? 0x191919)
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
        switch indexPath.row {
        case 0: self.textField("Название модели", value: self.model) { [weak self] in self?.model = $0 }
        case 1: self.textField("Название фона", value: self.backdrop) { [weak self] in self?.backdrop = $0 }
        case 2: self.textField("Цвет фона (RRGGBB)", value: self.color) { [weak self] in self?.color = $0.trimmingCharacters(in: CharacterSet(charactersIn: "#")) }
        case 3: self.choose("Узор", options: GlassgramGiftRecipe.Pattern.allCases.map { ($0.rawValue, $0) }) { [weak self] in self?.pattern = $0 }
        case 4: self.chooseSticker()
        case 5: self.choose("Количество подарков", options: (1...4).map { (String($0), $0) }) { [weak self] in self?.count = $0 }
        default: break
        }
    }

    private func chooseSticker() {
        let alert = UIAlertController(title: "Стикер результата", message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Из набора Telegram", style: .default) { [weak self] _ in
            guard let self else { return }
            let picker = GlassgramRecipePackList(context: self.context) { [weak self] data in
                guard let self else { return }
                self.sticker = data
                self.tableView.reloadData()
                self.navigationController?.popToViewController(self, animated: true)
            }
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
        guard !self.model.isEmpty, !self.backdrop.isEmpty, self.color.count == 6, let color = Int32(self.color, radix: 16), (0...0xffffff).contains(color),
              let sticker = self.sticker else { self.notice("Введи название, цвет в формате RRGGBB и выбери стикер."); return }
        let recipe = GlassgramGiftRecipe(kind: self.kind, giftId: self.giftId, giftName: self.giftName, count: self.count, modelName: self.model, backdropName: self.backdrop, backdropColor: color, pattern: self.pattern, sticker: sticker)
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

private final class GlassgramRecipePackList: UITableViewController {
    private let context: AccountContext
    private let select: (Data) -> Void
    private var packs: [StickerPackCollectionInfo] = []
    private var packsDisposable: Disposable?

    init(context: AccountContext, select: @escaping (Data) -> Void) {
        self.context = context
        self.select = select
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.packsDisposable?.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Наборы Telegram"
        self.packsDisposable = (self.context.account.postbox.itemCollectionsView(
            orderedItemListCollectionIds: [],
            namespaces: [Namespaces.ItemCollection.CloudStickerPacks, Namespaces.ItemCollection.CloudEmojiPacks],
            aroundIndex: nil, count: 1
        ) |> deliverOnMainQueue).start(next: { [weak self] view in
            guard let self else { return }
            self.packs = view.collectionInfos.compactMap { $0.1 as? StickerPackCollectionInfo }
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
            let pack = self.packs[indexPath.row]
            self.open(.id(id: pack.id.id, accessHash: pack.accessHash))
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
        self.navigationController?.pushViewController(GlassgramRecipePackGrid(context: self.context, reference: reference, select: self.select), animated: true)
    }
}

private final class GlassgramRecipePackGrid: UICollectionViewController, UICollectionViewDelegateFlowLayout {
    private let context: AccountContext
    private let reference: StickerPackReference
    private let select: (Data) -> Void
    private let pack = MetaDisposable()
    private let download = MetaDisposable()
    private var files: [TelegramMediaFile] = []
    private var loadingId: UUID?
    private let notice = UILabel()

    init(context: AccountContext, reference: StickerPackReference, select: @escaping (Data) -> Void) {
        self.context = context
        self.reference = reference
        self.select = select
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
                self.files = items.map { $0.file._parse() }.filter { $0.mimeType == "application/x-tgsticker" }
                self.notice.text = "В наборе нет анимированных стикеров .tgs."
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
            if let data, glassgramIsRecipeSticker(data) {
                self.select(data)
            } else {
                self.showError("Этот стикер не удалось прочитать.")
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
