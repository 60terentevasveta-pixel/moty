import UIKit
import AccountContext
import SwiftSignalKit
import TelegramCore

protocol GlassgramGiftCraftDataSource {
    var state: Signal<CraftGiftsContext.State, NoError> { get }
    var isLocal: Bool { get }
    func loadMore()
    func reload()
    func craft(references: [StarGiftReference]) -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError>
}

extension CraftGiftsContext: GlassgramGiftCraftDataSource {
    var isLocal: Bool { return false }
}

final class GlassgramLocalGiftCraftDataSource: GlassgramGiftCraftDataSource {
    let isLocal = true
    private let context: AccountContext
    private let collection: Int64
    private let key: String
    private let ownerName: String?
    private let statePromise = Promise<CraftGiftsContext.State>()

    init(context: AccountContext, collection: Int64, peerId: EnginePeer.Id, ownerName: String?) {
        self.context = context
        self.collection = collection
        self.key = GlassgramLocalStarGiftStore.collectionKey(peerId: peerId, accountId: context.account.peerId)
        self.ownerName = ownerName
        DispatchQueue.main.async { [weak self] in self?.reload() }
    }

    var state: Signal<CraftGiftsContext.State, NoError> { return self.statePromise.get() }

    func loadMore() {}

    func reload() {
        let gifts = self.collectionGifts().filter(self.canUse).map { gift in
            self.profileGift(gift, reference: .slug(slug: gift.slug))
        }
        let state = CraftGiftsContext.State(gifts: gifts, count: Int32(clamping: gifts.count), dataState: .ready(canLoadMore: false, nextOffset: nil))
        self.statePromise.set(.single(state))
    }

    private func collectionGifts() -> [StarGift.UniqueGift] {
        guard let data = UserDefaults.standard.data(forKey: self.key) else { return [] }
        return (try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data)) ?? []
    }

    private func canUse(_ gift: StarGift.UniqueGift) -> Bool {
        guard gift.giftId == self.collection, gift.giftAddress == nil, gift.hostPeerId == nil else { return false }
        if let chance = gift.craftChancePermille { return chance > 0 }
        return !gift.slug.hasPrefix("glassgram-craft-")
    }

    func craft(references: [StarGiftReference]) -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError> {
        let slugs = Set(references.compactMap { reference -> String? in
            if case let .slug(slug) = reference { return slug }
            return nil
        })
        guard (1...4).contains(slugs.count), slugs.count == references.count else {
            return .fail(.unavailable)
        }
        let attributes = self.context.engine.payments.getStarGiftUpgradeAttributes(giftId: self.collection)
        let availableModels = Signal<[StarGift.UniqueGift.Attribute], NoError> { subscriber in
            var models: [StarGift.UniqueGift.Attribute] = []
            return attributes.start(next: { value in
                let current = (value ?? []).filter {
                    if case let .model(_, _, _, crafted) = $0 { return crafted }
                    return false
                }
                if value != nil { models = current }
            }, completed: {
                subscriber.putNext(models)
                subscriber.putCompletion()
            })
        }
        return availableModels
        |> deliverOnMainQueue
        |> castError(CraftStarGiftError.self)
        |> mapToSignal { [weak self] models -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError> in
            guard let self else { return .fail(.unavailable) }
            let gifts = self.collectionGifts()
            let inputs = gifts.filter { slugs.contains($0.slug) && self.canUse($0) }
            guard inputs.count == slugs.count, let base = inputs.first else { return .fail(.unavailable) }
            guard let model = models.randomElement() else { return .fail(.unavailable) }
            let rest = base.attributes.filter {
                if case .model = $0 { return false }
                return true
            }
            let result = StarGift.UniqueGift(
                id: base.id, giftId: base.giftId, title: base.title, number: base.number,
                slug: "glassgram-craft-\(UUID().uuidString)", owner: self.ownerName.map { .name($0) }, attributes: [model] + rest,
                availability: base.availability, giftAddress: nil, resellAmounts: nil, resellForTonOnly: false,
                releasedBy: base.releasedBy, valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil,
                flags: [], themePeerId: nil, peerColor: nil, hostPeerId: nil,
                minOfferStars: nil, craftChancePermille: 0
            )
            guard let data = try? JSONEncoder().encode([result] + gifts.filter { !slugs.contains($0.slug) }) else {
                return .fail(.generic)
            }
            UserDefaults.standard.set(data, forKey: self.key)
            NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
            return .single(self.profileGift(result, reference: nil))
        }
    }

    private func profileGift(_ gift: StarGift.UniqueGift, reference: StarGiftReference?) -> ProfileGiftsContext.State.StarGift {
        return ProfileGiftsContext.State.StarGift(
            gift: .unique(gift), reference: reference, fromPeer: nil, date: 0,
            text: nil, entities: nil, nameHidden: false, savedToProfile: true, pinnedToTop: false,
            convertStars: nil, canUpgrade: false, canExportDate: nil, upgradeStars: nil, transferStars: nil,
            canTransferDate: nil, canResaleDate: nil, collectionIds: nil, prepaidUpgradeHash: nil,
            upgradeSeparate: false, dropOriginalDetailsStars: nil, number: gift.number, isRefunded: false, canCraftAt: nil
        )
    }
}
