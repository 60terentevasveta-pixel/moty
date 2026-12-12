import UIKit
import PhotosUI
import UniformTypeIdentifiers
import AccountContext
import EmojiTextAttachmentView
import SwiftSignalKit
import TelegramCore
import TextFormat

final class GlassgramLocalGiftCollectionController: UITableViewController, PHPickerViewControllerDelegate {
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let storageKey: String
    private var gifts: [StarGift.UniqueGift]
    private var regularGifts: [StarGift.Gift] = []
    private let lookup = MetaDisposable()
    private lazy var addButton = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addGift))

    init(context: AccountContext, peerId: EnginePeer.Id) {
        self.context = context
        self.peerId = peerId
        let storageKey = GlassgramLocalStarGiftStore.collectionKey(peerId: peerId, accountId: context.account.peerId)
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
        self.title = "Коллекция подарков"
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        self.navigationItem.rightBarButtonItems = [
            self.addButton,
            UIBarButtonItem(title: "Фон", style: .plain, target: self, action: #selector(self.chooseProfileMedia))
        ]
        self.tableView.register(GlassgramLocalGiftCell.self, forCellReuseIdentifier: "gift")
        self.tableView.rowHeight = 78
        self.tableView.tableFooterView = UIView()
        self.refreshEmptyState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.reloadCollection()
    }

    private func reloadCollection() {
        let data = UserDefaults.standard.data(forKey: self.storageKey)
        self.gifts = data.flatMap { try? JSONDecoder().decode([StarGift.UniqueGift].self, from: $0) } ?? []
        self.regularGifts = GlassgramLocalStarGiftStore.gifts(peerId: self.peerId, accountId: self.context.account.peerId)
        self.refreshEmptyState()
        self.tableView.reloadData()
    }

    private func refreshEmptyState() {
        if self.gifts.isEmpty && self.regularGifts.isEmpty {
            let label = UILabel()
            label.text = "Нажми «+», чтобы добавить подарок."
            label.textAlignment = .center
            label.numberOfLines = 0
            label.textColor = .secondaryLabel
            self.tableView.backgroundView = label
        } else {
            self.tableView.backgroundView = nil
        }
    }

    private var profileMediaKey: String { "glassgram.profileMedia." + self.storageKey }

    @objc private func chooseProfileMedia() {
        let menu = UIAlertController(title: "Фон профиля", message: nil, preferredStyle: .alert)
        menu.addAction(UIAlertAction(title: "Выбрать фото или видео", style: .default) { [weak self] _ in
            guard let self else { return }
            var configuration = PHPickerConfiguration()
            configuration.filter = .any(of: [.images, .videos])
            configuration.selectionLimit = 1
            let picker = PHPickerViewController(configuration: configuration)
            picker.delegate = self
            self.present(picker, animated: true)
        })
        if UserDefaults.standard.string(forKey: self.profileMediaKey) != nil {
            menu.addAction(UIAlertAction(title: "Сбросить фон", style: .destructive) { [weak self] _ in
                self?.setProfileMedia(nil)
            })
        }
        menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(menu, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        let finish: (String?) -> Void = { [weak self] name in
            DispatchQueue.main.async {
                guard let self else { return }
                if let name {
                    self.setProfileMedia(name)
                } else {
                    self.showNotice("Не удалось открыть выбранное фото или видео.")
                }
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
            provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, _ in
                guard let url else { finish(nil); return }
                do {
                    let name = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "mov" : url.pathExtension)
                    try FileManager.default.copyItem(at: url, to: GlassgramProfileMediaView.directory().appendingPathComponent(name))
                    finish(name)
                } catch {
                    finish(nil)
                }
            }
        } else {
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage, let data = image.jpegData(compressionQuality: 0.9) else { finish(nil); return }
                do {
                    let name = UUID().uuidString + ".jpg"
                    try data.write(to: GlassgramProfileMediaView.directory().appendingPathComponent(name), options: .atomic)
                    finish(name)
                } catch {
                    finish(nil)
                }
            }
        }
    }

    private func setProfileMedia(_ name: String?) {
        let defaults = UserDefaults.standard
        let previous = defaults.string(forKey: self.profileMediaKey)
        defaults.set(name, forKey: self.profileMediaKey)
        NotificationCenter.default.post(name: GlassgramProfileMediaView.changed, object: nil)
        if let previous, let folder = try? GlassgramProfileMediaView.directory() {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(previous))
        }
    }

    @objc private func close() {
        self.dismiss(animated: true)
    }

    @objc private func addGift() {
        let menu = UIAlertController(title: "Добавить подарок", message: nil, preferredStyle: .alert)
        menu.addAction(UIAlertAction(title: "Подарки за звёзды", style: .default) { [weak self] _ in
            guard let self else { return }
            self.navigationController?.pushViewController(GlassgramStarsCatalogController(context: self.context, peerId: self.peerId), animated: true)
        })
        menu.addAction(UIAlertAction(title: "Коллекционный по ссылке", style: .default) { [weak self] _ in
            DispatchQueue.main.async { self?.addCollectibleGift() }
        })
        menu.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(menu, animated: true)
    }

    private func addCollectibleGift() {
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
        self.lookup.set((self.context.engine.payments.getUniqueStarGift(slug: slug)
        |> deliverOnMainQueue).start(next: { [weak self] gift in
            guard let self else { return }
            self.addButton.isEnabled = true
            guard !self.gifts.contains(where: { $0.slug.caseInsensitiveCompare(gift.slug) == .orderedSame }) else { return }
            let updated = [gift] + self.gifts
            guard let data = try? JSONEncoder().encode(updated) else {
                self.showNotice("Не удалось сохранить подарок.")
                return
            }
            UserDefaults.standard.set(data, forKey: self.storageKey)
            self.gifts = updated
            self.refreshEmptyState()
            self.tableView.reloadData()
            NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        }, error: { [weak self] _ in
            self?.addButton.isEnabled = true
            self?.showNotice("Не удалось загрузить подарок. Проверь ссылку и подключение.")
        }))
    }

    private func showNotice(_ text: String) {
        let alert = UIAlertController(title: "Коллекция подарков", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return section == 0 ? self.gifts.count : self.regularGifts.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard self.tableView(tableView, numberOfRowsInSection: section) > 0 else { return nil }
        return section == 0 ? "Коллекционные" : "Подарки за звёзды"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            let gift = self.regularGifts[indexPath.row]
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.textLabel?.text = gift.title ?? "Подарок за звёзды"
            cell.detailTextLabel?.text = "\(gift.price) ★ · #\(gift.id)"
            cell.selectionStyle = .none
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "gift", for: indexPath) as! GlassgramLocalGiftCell
        cell.configure(gift: self.gifts[indexPath.row], context: self.context)
        return cell
    }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let slug = indexPath.section == 0 ? self.gifts[indexPath.row].slug : nil
        let regular = indexPath.section == 1 ? self.regularGifts[indexPath.row] : nil
        let action = UIContextualAction(style: .destructive, title: "Удалить") { [weak self] _, _, completion in
            guard let self else { completion(false); return }
            if let regular {
                guard GlassgramLocalStarGiftStore.remove(regular, peerId: self.peerId, accountId: self.context.account.peerId) else {
                    completion(false)
                    return
                }
            } else if let slug {
                let defaults = UserDefaults.standard
                guard let data = defaults.data(forKey: self.storageKey),
                      let current = try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data),
                      let updated = try? JSONEncoder().encode(current.filter { $0.slug != slug }) else {
                    completion(false)
                    return
                }
                defaults.set(updated, forKey: self.storageKey)
                NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
            }
            completion(true)
            self.reloadCollection()
        }
        let actions = UISwipeActionsConfiguration(actions: [action])
        actions.performsFirstActionWithFullSwipe = false
        return actions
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
        self.name.text = gift.slug.hasPrefix("glassgram-seasonal-") ? gift.title : "\(gift.title) #\(gift.number)"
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
