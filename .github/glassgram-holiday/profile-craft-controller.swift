import UIKit
import AccountContext
import EmojiTextAttachmentView
import GiftCraftScreen
import SwiftSignalKit
import TelegramCore
import TextFormat

final class GlassgramProfileCraftController: UIViewController {
    private let context: AccountContext
    private let inputs: [StarGift.UniqueGift]
    private let storageKey: String
    private let stateDisposable = MetaDisposable()
    private var catalog: ResaleGiftsContext?
    private var cube: GlassgramCraftCubeView?
    private let titleLabel = UILabel()
    private let resultView = UIView()
    private let done = UIButton(type: .system)
    private var didStart = false
    private var animationEnded = false
    private var lookupEnded = false
    private var result: StarGift.UniqueGift?
    private var remainingPages = 4

    init(context: AccountContext, inputs: [StarGift.UniqueGift]) {
        self.context = context
        self.inputs = inputs
        self.storageKey = "glassgram.localGiftCollection.\(context.account.peerId.toInt64())"
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { self.stateDisposable.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemBackground
        self.titleLabel.text = "Локальный крафт"
        self.titleLabel.font = .preferredFont(forTextStyle: .headline)
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 0

        let cube = GlassgramCraftCubeView(gifts: self.inputs.map { self.modelView($0, size: 76) })
        self.cube = cube
        self.resultView.isHidden = true
        self.done.setTitle("Готово", for: .normal)
        self.done.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        self.done.isHidden = true

        let content = UIStackView(arrangedSubviews: [self.titleLabel, cube, self.resultView, self.done])
        content.axis = .vertical
        content.spacing = 12
        content.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            content.trailingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            content.centerYAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.centerYAnchor),
            cube.heightAnchor.constraint(equalToConstant: 252),
            self.resultView.heightAnchor.constraint(equalToConstant: 144)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !self.didStart, let collection = self.inputs.first?.giftId else { return }
        self.didStart = true
        self.isModalInPresentation = true
        self.cube?.play { [weak self] in
            self?.animationEnded = true
            self?.showResultWhenReady()
        }

        let catalog = ResaleGiftsContext(account: self.context.account, giftId: collection, forCrafting: true)
        self.catalog = catalog
        self.waitForListings(catalog, after: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 24) { [weak self] in
            guard let self, !self.lookupEnded else { return }
            self.finishLookup(nil)
        }
    }

    private func waitForListings(_ catalog: ResaleGiftsContext, after previousCount: Int) {
        self.stateDisposable.set((catalog.state
        |> filter { state in
            guard state.count != nil, case let .ready(canLoadMore, _) = state.dataState else { return false }
            return previousCount == 0 || state.gifts.count > previousCount || !canLoadMore
        }
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self, !self.lookupEnded else { return }
            let occupied = Set(self.readCollection().map { $0.slug.lowercased() })
            let candidates = state.gifts.compactMap { entry -> StarGift.UniqueGift? in
                guard case let .unique(gift) = entry, !occupied.contains(gift.slug.lowercased()),
                      gift.attributes.contains(where: {
                          if case let .model(_, _, _, crafted) = $0 { return crafted }
                          return false
                      }) else { return nil }
                return gift
            }
            if let result = candidates.randomElement() {
                self.finishLookup(result)
            } else if case .ready(true, _) = state.dataState, self.remainingPages > 0, !state.gifts.isEmpty {
                self.remainingPages -= 1
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.lookupEnded else { return }
                    catalog.loadMore()
                    self.waitForListings(catalog, after: state.gifts.count)
                }
            } else {
                self.finishLookup(nil)
            }
        }))
    }

    private func finishLookup(_ result: StarGift.UniqueGift?) {
        self.lookupEnded = true
        self.result = result
        self.stateDisposable.set(nil)
        self.catalog = nil
        self.showResultWhenReady()
    }

    private func readCollection() -> [StarGift.UniqueGift] {
        guard let data = UserDefaults.standard.data(forKey: self.storageKey) else { return [] }
        return (try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data)) ?? []
    }

    private func showResultWhenReady() {
        guard self.animationEnded, self.lookupEnded, self.done.isHidden else { return }
        self.cube?.isHidden = true
        self.done.isHidden = false
        self.isModalInPresentation = false
        guard let gift = self.result else {
            self.titleLabel.text = "Не нашлась доступная крафтовая модель. Подарки остались в профиле."
            return
        }

        let current = self.readCollection()
        let consumed = Set(self.inputs.map { $0.slug })
        guard consumed.isSubset(of: Set(current.map { $0.slug })),
              !current.contains(where: { $0.slug.caseInsensitiveCompare(gift.slug) == .orderedSame }),
              let data = try? JSONEncoder().encode([gift] + current.filter { !consumed.contains($0.slug) }) else {
            self.titleLabel.text = "Коллекция изменилась. Подарки не списаны."
            return
        }
        UserDefaults.standard.set(data, forKey: self.storageKey)
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        self.titleLabel.text = "\(gift.title) #\(gift.number)"
        self.resultView.isHidden = false
        self.view.layoutIfNeeded()
        let model = self.modelView(gift, size: 144)
        model.center = CGPoint(x: self.resultView.bounds.midX, y: self.resultView.bounds.midY)
        model.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        self.resultView.addSubview(model)
    }

    private func modelView(_ gift: StarGift.UniqueGift, size: CGFloat) -> UIView {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
        for attribute in gift.attributes {
            guard case let .model(_, file, _, _) = attribute else { continue }
            let layer = InlineStickerItemLayer(
                context: self.context, userLocation: .other, attemptSynchronousLoad: true,
                emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
                file: file, cache: self.context.animationCache, renderer: self.context.animationRenderer,
                placeholderColor: .clear, pointSize: CGSize(width: size, height: size)
            )
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            layer.isVisibleForAnimations = true
            break
        }
        return view
    }
}
