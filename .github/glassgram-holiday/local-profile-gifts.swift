import UIKit
import AccountContext
import EmojiTextAttachmentView
import GiftCraftScreen
import SwiftSignalKit
import TelegramCore
import TextFormat

final class GlassgramLocalGiftCollectionController: UITableViewController {
    private let context: AccountContext
    private let storageKey: String
    private var gifts: [StarGift.UniqueGift]
    private let lookup = MetaDisposable()
    private var selectedSlugs = Set<String>()
    private var isCrafting = false
    private var craftCatalog: ResaleGiftsContext?
    private lazy var craftButton = UIBarButtonItem(title: "Крафт", style: .done, target: self, action: #selector(confirmCraft))
    private lazy var addButton = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addGift))

    init(context: AccountContext) {
        self.context = context
        let storageKey = "glassgram.localGiftCollection.\(context.account.peerId.toInt64())"
        self.storageKey = storageKey
        if let data = UserDefaults.standard.data(forKey: storageKey) {
            self.gifts = (try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data)) ?? []
        } else {
            self.gifts = []
        }
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { self.lookup.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Локальная коллекция"
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        self.navigationItem.rightBarButtonItems = [self.addButton, self.craftButton]
        self.refreshCraftControls()
        self.tableView.register(GlassgramLocalGiftCell.self, forCellReuseIdentifier: "gift")
        self.tableView.rowHeight = 78
        self.tableView.tableFooterView = UIView()
        self.refreshEmptyState()
    }

    private func refreshEmptyState() {
        if self.gifts.isEmpty {
            let label = UILabel()
            label.text = "Нажми «+» и вставь ссылку t.me/nft/…"
            label.textAlignment = .center
            label.numberOfLines = 0
            label.textColor = .secondaryLabel
            self.tableView.backgroundView = label
        } else {
            self.tableView.backgroundView = nil
        }
    }

    @objc private func close() {
        self.dismiss(animated: true)
    }

    @objc private func addGift() {
        let prompt = UIAlertController(title: "Добавить подарок", message: "Вставь ссылку на существующий коллекционный подарок.", preferredStyle: .alert)
        prompt.addTextField { field in
            field.placeholder = "https://t.me/nft/…"
            field.keyboardType = .URL
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
        }
        prompt.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        prompt.addAction(UIAlertAction(title: "Добавить", style: .default) { [weak self, weak prompt] _ in
            let input = prompt?.textFields?.first?.text ?? ""
            DispatchQueue.main.async { self?.resolveGift(input) }
        })
        self.present(prompt, animated: true)
    }

    private func resolveGift(_ input: String) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URLComponents(string: text.contains("://") ? text : "https://" + text)
        let path = url?.path.split(separator: "/") ?? []
        guard let host = url?.host?.lowercased(), ["t.me", "telegram.me", "www.t.me"].contains(host),
              path.count == 2, path[0].lowercased() == "nft" else {
            self.showNotice("Нужна ссылка вида t.me/nft/Название-123.")
            return
        }
        let slug = String(path[1])
        guard !self.gifts.contains(where: { $0.slug.caseInsensitiveCompare(slug) == .orderedSame }) else {
            self.showNotice("Этот подарок уже в коллекции.")
            return
        }
        self.addButton.isEnabled = false
        self.craftButton.isEnabled = false
        self.lookup.set((self.context.engine.payments.getUniqueStarGift(slug: slug)
        |> deliverOnMainQueue).start(next: { [weak self] gift in
            guard let self else { return }
            self.refreshCraftControls()
            guard !self.gifts.contains(where: { $0.slug.caseInsensitiveCompare(gift.slug) == .orderedSame }) else { return }
            if !self.saveCollection([gift] + self.gifts) {
                self.showNotice("Не удалось сохранить подарок.")
            }
        }, error: { [weak self] _ in
            self?.refreshCraftControls()
            self?.showNotice("Не удалось загрузить подарок. Проверь ссылку и подключение.")
        }))
    }

    private func refreshCraftControls() {
        self.addButton.isEnabled = !self.isCrafting
        self.craftButton.isEnabled = !self.selectedSlugs.isEmpty && !self.isCrafting
        self.craftButton.title = self.selectedSlugs.isEmpty ? "Крафт" : "Крафт (\(self.selectedSlugs.count))"
    }

    private func saveCollection(_ gifts: [StarGift.UniqueGift]) -> Bool {
        guard let data = try? JSONEncoder().encode(gifts) else { return false }
        UserDefaults.standard.set(data, forKey: self.storageKey)
        self.gifts = gifts
        self.selectedSlugs.formIntersection(Set(gifts.map { $0.slug }))
        self.refreshCraftControls()
        self.refreshEmptyState()
        self.tableView.reloadData()
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        return true
    }

    @objc private func confirmCraft() {
        let inputs = self.gifts.filter { self.selectedSlugs.contains($0.slug) }
        guard !self.isCrafting, (1...4).contains(inputs.count), inputs.allSatisfy({ ($0.craftChancePermille ?? 0) > 0 }) else { return }
        let alert = UIAlertController(
            title: "Локальный крафт", message: "Выбранные карточки в Glassgram заменит одна случайная модель, которая доступна через крафт этой коллекции.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Создать", style: .default) { [weak self] _ in
            self?.beginCraft(inputs)
        })
        self.present(alert, animated: true)
    }

    private func beginCraft(_ inputs: [StarGift.UniqueGift]) {
        self.isCrafting = true
        self.isModalInPresentation = true
        self.navigationItem.leftBarButtonItem?.isEnabled = false
        self.refreshCraftControls()
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.startAnimating()
        self.navigationItem.titleView = spinner
        let collections = Set(inputs.map { $0.giftId }).shuffled()
        self.loadCraftResult(collections: collections[...], inputs: inputs)
    }

    private func loadCraftResult(collections: ArraySlice<Int64>, inputs: [StarGift.UniqueGift]) {
        guard let collection = collections.first else {
            self.finishCraftUI()
            self.showNotice("Подходящие модели не найдены. Подарки остались в профиле.")
            return
        }
        let catalog = ResaleGiftsContext(account: self.context.account, giftId: collection, forCrafting: true)
        self.craftCatalog = catalog
        self.lookup.set((catalog.state
        |> filter { state in
            if case .ready = state.dataState { return state.count != nil }
            return false
        }
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self, self.isCrafting else { return }
            let occupied = Set(self.gifts.map { $0.slug.lowercased() })
            let usedModels = Set(inputs.filter { $0.giftId == collection }.compactMap { self.modelName($0) })
            let candidates = state.gifts.compactMap { entry -> StarGift.UniqueGift? in
                guard case let .unique(gift) = entry, !occupied.contains(gift.slug.lowercased()),
                      let model = self.modelName(gift), !usedModels.contains(model),
                      gift.attributes.contains(where: {
                          if case let .model(_, _, _, crafted) = $0 { return crafted }
                          return false
                      }) else { return nil }
                return gift
            }
            guard let result = candidates.randomElement() else {
                self.loadCraftResult(collections: collections.dropFirst(), inputs: inputs)
                return
            }
            self.applyCraft(result: result, inputs: inputs)
        }))
    }

    private func modelName(_ gift: StarGift.UniqueGift) -> String? {
        for attribute in gift.attributes {
            if case let .model(name, _, _, _) = attribute { return name }
        }
        return nil
    }

    private func finishCraftUI() {
        self.isCrafting = false
        self.craftCatalog = nil
        self.isModalInPresentation = false
        self.navigationItem.leftBarButtonItem?.isEnabled = true
        self.navigationItem.titleView = nil
        self.refreshCraftControls()
    }

    private func applyCraft(result: StarGift.UniqueGift, inputs: [StarGift.UniqueGift]) {
        let consumed = Set(inputs.map { $0.slug })
        guard let data = UserDefaults.standard.data(forKey: self.storageKey),
              let current = try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data),
              consumed.isSubset(of: Set(current.map { $0.slug })),
              !current.contains(where: { $0.slug.caseInsensitiveCompare(result.slug) == .orderedSame }),
              self.saveCollection([result] + current.filter { !consumed.contains($0.slug) }) else {
            self.finishCraftUI()
            self.showNotice("Коллекция изменилась или результат не сохранился. Попробуй ещё раз.")
            return
        }
        self.finishCraftUI()

        let reveal = UIViewController()
        reveal.view.backgroundColor = .systemBackground
        reveal.title = "Результат крафта"
        let card = GlassgramLocalGiftCell(style: .default, reuseIdentifier: nil)
        card.configure(gift: result, context: self.context)
        let done = UIButton(type: .system)
        done.setTitle("Готово", for: .normal)
        done.addAction(UIAction { [weak reveal] _ in reveal?.dismiss(animated: true) }, for: .touchUpInside)
        let stickers = inputs.map { gift -> UIView in
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 76, height: 76))
            if let file = gift.attributes.compactMap({ attribute -> TelegramMediaFile? in
                if case let .model(_, file, _, _) = attribute { return file }
                return nil
            }).first {
                let layer = InlineStickerItemLayer(
                    context: self.context, userLocation: .other, attemptSynchronousLoad: true,
                    emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
                    file: file, cache: self.context.animationCache, renderer: self.context.animationRenderer,
                    placeholderColor: .clear, pointSize: CGSize(width: 76, height: 76)
                )
                layer.frame = view.bounds
                view.layer.addSublayer(layer)
                layer.isVisibleForAnimations = true
            }
            return view
        }
        let cube = GlassgramCraftCubeView(gifts: stickers)
        card.isHidden = true
        done.isHidden = true
        let stack = UIStackView(arrangedSubviews: [cube, card, done])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        reveal.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: reveal.view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: reveal.view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: reveal.view.safeAreaLayoutGuide.centerYAnchor),
            card.heightAnchor.constraint(equalToConstant: 92),
            cube.heightAnchor.constraint(equalToConstant: 245)
        ])
        if let sheet = reveal.sheetPresentationController {
            sheet.detents = [.medium()]
            sheet.prefersGrabberVisible = true
        }
        card.alpha = 0
        card.transform = UIAccessibility.isReduceMotionEnabled ? .identity : CGAffineTransform(scaleX: 0.65, y: 0.65)
        self.present(reveal, animated: true) {
            cube.play {
                cube.isHidden = true
                card.isHidden = false
                done.isHidden = false
                UIView.animate(withDuration: 0.4) {
                    card.alpha = 1
                    card.transform = .identity
                }
            }
        }
    }


    private func showNotice(_ text: String) {
        let alert = UIAlertController(title: "Локальная коллекция", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.gifts.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "gift", for: indexPath) as! GlassgramLocalGiftCell
        let gift = self.gifts[indexPath.row]
        cell.configure(gift: gift, context: self.context)
        cell.accessoryType = self.selectedSlugs.contains(gift.slug) ? .checkmark : .none
        cell.contentView.alpha = (gift.craftChancePermille ?? 0) > 0 ? 1 : 0.5
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard !self.isCrafting, self.addButton.isEnabled else { return }
        let gift = self.gifts[indexPath.row]
        guard (gift.craftChancePermille ?? 0) > 0 else {
            self.showNotice("Telegram не указывает для этого подарка возможность крафта.")
            return
        }
        if let first = self.gifts.first(where: { self.selectedSlugs.contains($0.slug) }), first.giftId != gift.giftId {
            self.showNotice("Для одного крафта выбери подарки из одной коллекции.")
            return
        }
        let slug = gift.slug
        if self.selectedSlugs.contains(slug) {
            self.selectedSlugs.remove(slug)
        } else if self.selectedSlugs.count < 4 {
            self.selectedSlugs.insert(slug)
        }
        self.refreshCraftControls()
        tableView.reloadRows(at: [indexPath], with: .none)
    }
}

private final class GlassgramLocalGiftCell: UITableViewCell {
    private var model: InlineStickerItemLayer?
    private let portrait = UIView()
    private let name = UILabel()
    private let details = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.selectionStyle = .none
        self.name.font = .preferredFont(forTextStyle: .headline)
        self.details.font = .preferredFont(forTextStyle: .subheadline)
        self.details.textColor = .secondaryLabel
        let labels = UIStackView(arrangedSubviews: [self.name, self.details])
        labels.axis = .vertical
        labels.spacing = 4
        let row = UIStackView(arrangedSubviews: [self.portrait, labels])
        row.alignment = .center
        row.spacing = 12
        self.contentView.addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: self.contentView.layoutMarginsGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: self.contentView.layoutMarginsGuide.trailingAnchor),
            row.centerYAnchor.constraint(equalTo: self.contentView.centerYAnchor),
            self.portrait.widthAnchor.constraint(equalToConstant: 56),
            self.portrait.heightAnchor.constraint(equalToConstant: 56)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(gift: StarGift.UniqueGift, context: AccountContext) {
        self.name.text = "\(gift.title) #\(gift.number)"
        self.details.text = nil
        self.model?.removeFromSuperlayer()
        self.model = nil
        for attribute in gift.attributes {
            guard case let .model(name, file, _, _) = attribute else { continue }
            self.details.text = name
            let layer = InlineStickerItemLayer(
                context: context, userLocation: .other, attemptSynchronousLoad: true,
                emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
                file: file, cache: context.animationCache, renderer: context.animationRenderer,
                placeholderColor: .clear, pointSize: CGSize(width: 56, height: 56)
            )
            layer.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
            self.portrait.layer.addSublayer(layer)
            layer.isVisibleForAnimations = true
            self.model = layer
            break
        }
    }
}
