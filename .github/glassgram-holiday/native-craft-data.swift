import UIKit
import AccountContext
import SwiftSignalKit
import TelegramCore

protocol GlassgramGiftCraftDataSource {
    var state: Signal<CraftGiftsContext.State, NoError> { get }
    var isLocal: Bool { get }
    func loadMore()
    func reload()
    func removeGifts(references: [StarGiftReference])
    var requiredSelectionCount: Int? { get }
    func craft(references: [StarGiftReference]) -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError>
}

extension GlassgramGiftCraftDataSource {
    // Older Telegram versions have no removal callback. Local recipes consume inputs when saving the result.
    func removeGifts(references: [StarGiftReference]) {}
    var requiredSelectionCount: Int? { return nil }
}

extension CraftGiftsContext: GlassgramGiftCraftDataSource {
    var isLocal: Bool { return false }
}

final class GlassgramLocalGiftCraftDataSource: GlassgramGiftCraftDataSource {
    let isLocal = true
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let collection: Int64
    private let ingredientPrefix: String?
    private let customRecipe: GlassgramGiftRecipe?
    private let startsWithRecipeIngredient: Bool
    var requiredSelectionCount: Int? { self.customRecipe?.count ?? self.ingredientPrefix.map { _ in 4 } }
    private var winterBearRecipe: Bool { self.ingredientPrefix == GlassgramLocalStarGiftStore.winterBearIngredientPrefix }
    private var sundaeRecipe: Bool { self.ingredientPrefix == GlassgramLocalStarGiftStore.sundaeIngredientPrefix }
    private let key: String
    private let statePromise = Promise<CraftGiftsContext.State>()

    init(context: AccountContext, collection: Int64, peerId: EnginePeer.Id, startingSlug: String) {
        self.context = context
        self.peerId = peerId
        self.collection = collection
        let startsWithRecipeIngredient = startingSlug.hasPrefix(GlassgramGiftRecipe.craftIngredientPrefix)
        self.startsWithRecipeIngredient = startsWithRecipeIngredient
        let ingredientPrefix = GlassgramLocalStarGiftStore.fourGiftCraftIngredientPrefix(startingSlug)
        if startsWithRecipeIngredient {
            self.customRecipe = GlassgramGiftRecipe.recipe(.craft, giftId: collection, accountId: context.account.peerId)
                .flatMap { startingSlug.hasPrefix($0.ingredientPrefix) ? $0 : nil }
        } else if ingredientPrefix == nil, !startingSlug.hasPrefix("glassgram-seasonal-"), !startingSlug.hasPrefix("glassgram-outfit-") {
            self.customRecipe = GlassgramGiftRecipe.recipe(.collectibleCraft, giftId: collection, accountId: context.account.peerId)
        } else {
            self.customRecipe = nil
        }
        self.ingredientPrefix = ingredientPrefix
        self.key = GlassgramLocalStarGiftStore.collectionKey(peerId: peerId, accountId: context.account.peerId)
        DispatchQueue.main.async { [weak self] in self?.reload() }
    }

    var state: Signal<CraftGiftsContext.State, NoError> { return self.statePromise.get() }

    func loadMore() {}

    func reload() {
        let items: [StarGift.UniqueGift]
        if self.collection == GlassgramLocalStarGiftStore.figureId && self.customRecipe == nil && !self.startsWithRecipeIngredient {
            items = self.figureParts()
        } else {
            items = self.collectionGifts().filter(self.canUse)
        }
        let gifts = items.map { gift in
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
        if self.customRecipe?.kind == .collectibleCraft {
            return !gift.slug.hasPrefix("glassgram-seasonal-") && !gift.slug.hasPrefix("glassgram-outfit-")
        }
        if self.startsWithRecipeIngredient {
            guard let recipe = self.customRecipe, gift.slug.hasPrefix(recipe.ingredientPrefix),
                  let slot = Int(gift.slug.dropFirst(recipe.ingredientPrefix.count)), (1...recipe.count).contains(slot) else { return false }
        } else {
            guard !gift.slug.hasPrefix(GlassgramGiftRecipe.craftIngredientPrefix),
                  GlassgramLocalStarGiftStore.fourGiftCraftIngredientPrefix(gift.slug) == self.ingredientPrefix else { return false }
        }
        if let chance = gift.craftChancePermille { return chance > 0 }
        return !gift.slug.hasPrefix("glassgram-craft-")
    }

    private func figureParts() -> [StarGift.UniqueGift] {
        var parts = GlassgramLocalStarGiftStore.gifts(peerId: self.peerId, accountId: self.context.account.peerId)
            .compactMap { GlassgramLocalStarGiftStore.figurePart($0) }
        if GlassgramLocalStarGiftStore.figureUsesPepe,
           let sword = self.collectionGifts().first(where: { $0.slug.lowercased() == GlassgramLocalStarGiftStore.figureSwordSlug }) {
            parts.append(StarGift.UniqueGift(
                id: sword.id, giftId: sword.giftId, title: sword.title, number: sword.number, slug: sword.slug,
                owner: sword.owner, attributes: sword.attributes, availability: sword.availability,
                giftAddress: nil, resellAmounts: nil, resellForTonOnly: false, releasedBy: sword.releasedBy,
                valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil, flags: [],
                themePeerId: nil, peerColor: nil, hostPeerId: nil, minOfferStars: nil, craftChancePermille: 90
            ))
        }
        return parts
    }

    private func dressFigure(_ slugs: Set<String>) -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError> {
        let parts = self.figureParts()
        let usesRedo = GlassgramLocalStarGiftStore.figureUsesRedo
        let usesPepe = GlassgramLocalStarGiftStore.figureUsesPepe
        let usesCandle = GlassgramLocalStarGiftStore.figureUsesCandle
        let modelAsset = usesCandle ? "GlassgramCandleDurov" : usesPepe ? "GlassgramDurovPepes" : (usesRedo ? "GlassgramRedo" : "GlassgramDressedUp")
        let modelId: Int64 = usesCandle ? -915205 : usesPepe ? -915203 : (usesRedo ? -915202 : -915200)
        guard slugs.count == GlassgramLocalStarGiftStore.figureIngredientCount, Set(parts.map { $0.slug }) == slugs,
              let base = parts.first(where: { $0.giftId == GlassgramLocalStarGiftStore.figureId }),
              let model = self.animation(modelAsset, id: modelId),
              let eye = self.animation(usesPepe ? "GlassgramPepePattern" : "GlassgramEye", id: usesPepe ? -915204 : -915201) else { return .fail(.unavailable) }
        let result = StarGift.UniqueGift(
            id: Int64.random(in: Int64.min ... -1), giftId: base.giftId, title: "Durov Figure", number: usesPepe ? 777 : 2482,
            slug: "glassgram-craft-figure-\(UUID().uuidString)", owner: .peerId(self.peerId),
            attributes: [
                .model(name: usesCandle ? "Candle Durov" : usesPepe ? "Durov Pepes" : (usesRedo ? "Redo" : "Dressed Up"), file: model, rarity: usesCandle || usesPepe ? .legendary : .rare, crafted: true),
                usesCandle ? .backdrop(name: "Black", id: 915001, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(10)) : usesPepe ? .backdrop(name: "Shamrock Green", id: 915203, innerColor: 0x5aae72, outerColor: 0x23633e, patternColor: 0x154e33, textColor: 0xffffff, rarity: .permille(10)) : .backdrop(name: "Midnight Blue", id: 915200, innerColor: 0x455b73, outerColor: 0x172637, patternColor: 0x0d1b2c, textColor: 0xffffff, rarity: .rare),
                .pattern(name: usesPepe ? "Pepe" : "All-Seeing Eye", file: eye, rarity: usesPepe ? .permille(5) : .rare)
            ],
            availability: usesPepe ? .init(issued: 1, total: 5000) : base.availability, giftAddress: nil, resellAmounts: nil, resellForTonOnly: false,
            releasedBy: base.releasedBy, valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil, flags: [],
            themePeerId: nil, peerColor: nil, hostPeerId: nil, minOfferStars: nil, craftChancePermille: 0
        )
        guard GlassgramLocalStarGiftStore.saveFigure(result, peerId: self.peerId, accountId: self.context.account.peerId) else { return .fail(.unavailable) }
        return .single(self.profileGift(result, reference: nil))
    }

    func craft(references: [StarGiftReference]) -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError> {
        let slugs = Set(references.compactMap { reference -> String? in
            if case let .slug(slug) = reference { return slug }
            return nil
        })
        guard (1...4).contains(slugs.count), slugs.count == references.count else {
            return .fail(.unavailable)
        }
        if self.collection == GlassgramLocalStarGiftStore.figureId && self.customRecipe == nil && !self.startsWithRecipeIngredient { return self.dressFigure(slugs) }
        let selected = self.collectionGifts().filter { slugs.contains($0.slug) && self.canUse($0) }
        if self.startsWithRecipeIngredient || self.customRecipe != nil {
            guard let recipe = self.customRecipe, selected.count == recipe.count, slugs.count == recipe.count,
                  let attributes = recipe.attributes(account: self.context.account) else { return .fail(.unavailable) }
            return self.finishCraft(slugs: slugs, attributes: attributes, title: recipe.displayGiftTitle)
        }
        if let ingredientPrefix = self.ingredientPrefix {
            let expected = Set((1...4).map { ingredientPrefix + String($0) })
            guard selected.count == 4, slugs == expected else { return .fail(.unavailable) }
        }
        if self.sundaeRecipe {
            guard let model = self.animation("GlassgramSundaeCraft", id: -915385),
                  let spark = self.animation("GlassgramHeartSpark", id: -915004) else { return .fail(.unavailable) }
            return self.finishCraft(slugs: slugs, attributes: [
                .model(name: "Ruby Sundae", file: model, rarity: .legendary, crafted: true),
                .backdrop(name: "Black", id: 915001, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(10)),
                .pattern(name: "Spark", file: spark, rarity: .permille(5))
            ], title: "Ice Cream Sundae")
        }
        if self.winterBearRecipe {
            guard let model = self.animation("GlassgramRocketGingerbreadBear", id: -915366),
                  let hat = self.animation("GlassgramSantaHat", id: -915041) else { return .fail(.unavailable) }
            return self.finishCraft(slugs: slugs, attributes: [
                .model(name: "Winter Bear", file: model, rarity: .permille(10), crafted: true),
                .backdrop(name: "Black", id: 915001, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(5)),
                .pattern(name: "Santa Hat", file: hat, rarity: .permille(5))
            ], title: "Winter Bear")
        }
        let champagneSet = Set((1...4).map { "glassgram-seasonal-champagne-\($0)" })
        if selected.count == 4, slugs == champagneSet {
            guard let model = self.animation("GlassgramBocal", id: -915056),
                  let symbol = self.animation("GlassgramHeartSpark", id: -915004) else { return .fail(.unavailable) }
            return self.finishCraft(slugs: slugs, attributes: [
                .model(name: "Bocal", file: model, rarity: .legendary, crafted: true),
                .backdrop(name: "Black", id: 915001, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(10)),
                .pattern(name: "Spark", file: symbol, rarity: .permille(3))
            ], title: "Bocal")
        }
        let seasonalSet: Set<String> = ["glassgram-seasonal-Patrick", "glassgram-seasonal-Halloween", "glassgram-seasonal-Santa", "glassgram-seasonal-Valentine"]
        if selected.count == 4, slugs == seasonalSet || selected.allSatisfy({ $0.slug.hasPrefix("glassgram-bear-") }) || selected.allSatisfy({ $0.title.caseInsensitiveCompare("Toy Bear") == .orderedSame }) {
            guard let attributes = self.grinchAttributes() else { return .fail(.unavailable) }
            return self.finishCraft(slugs: slugs, attributes: attributes, title: "Love bear")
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
            guard let model = models.randomElement(), let base = self.collectionGifts().first(where: { slugs.contains($0.slug) && self.canUse($0) }) else {
                return .fail(.unavailable)
            }
            return self.finishCraft(slugs: slugs, attributes: [model] + base.attributes.filter { $0.attributeType != .model })
        }
    }

    private func animation(_ name: String, id: Int64) -> TelegramMediaFile? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "tgs"),
                  let data = try? Data(contentsOf: url) else { return nil }
            return GlassgramLocalStarGiftStore.heartMedia(account: self.context.account, data: data, name: url.lastPathComponent, ext: "tgs", id: id)
        }

    private func grinchAttributes() -> [StarGift.UniqueGift.Attribute]? {
        guard let grinch = animation("GlassgramGrinch", id: -915040),
              let hat = animation("GlassgramSantaHat", id: -915041) else { return nil }
        return [
            .model(name: "Toy", file: grinch, rarity: .legendary, crafted: true),
            .backdrop(name: "Black", id: 915001, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(10)),
            .pattern(name: "Santa Hat", file: hat, rarity: .permille(5))
        ]
    }

    private func finishCraft(slugs: Set<String>, attributes: [StarGift.UniqueGift.Attribute], title: String? = nil) -> Signal<ProfileGiftsContext.State.StarGift, CraftStarGiftError> {
        let gifts = self.collectionGifts()
        let inputs = gifts.filter { slugs.contains($0.slug) && self.canUse($0) }
        guard inputs.count == slugs.count, let base = inputs.first else { return .fail(.unavailable) }
        let resultId = self.ingredientPrefix != nil || self.customRecipe != nil ? Int64.random(in: Int64.min ... -1) : base.id
        let number: Int32
        let availability: StarGift.UniqueGift.Availability
        if self.customRecipe != nil {
            let previous = gifts.filter { $0.giftId == base.giftId && $0.slug.hasPrefix("glassgram-craft-") }
            let total = max(10_000, previous.map { $0.availability.total }.max() ?? 0)
            let used = Set(gifts.filter { $0.giftId == base.giftId && !$0.slug.hasPrefix("glassgram-seasonal-") && (1...total).contains($0.number) }.map { $0.number })
            guard used.count < Int(total) else { return .fail(.unavailable) }
            var candidate = Int32.random(in: 1...total)
            while used.contains(candidate) { candidate = candidate == total ? 1 : candidate + 1 }
            number = candidate
            availability = .init(issued: max(number, previous.map { $0.availability.issued }.max() ?? 0), total: total)
        } else if self.sundaeRecipe {
            let lastNumber = gifts.filter { $0.slug.hasPrefix(GlassgramLocalStarGiftStore.sundaeCraftPrefix) }.map(\.number).max() ?? 0
            number = Int32(clamping: Int64(lastNumber) + 1)
            availability = .init(issued: number, total: number)
        } else if self.winterBearRecipe {
            number = 482
            availability = .init(issued: 482, total: 500)
        } else if title == "Love bear" {
            number = 1
            availability = .init(issued: 1, total: 100)
        } else {
            number = base.number
            availability = base.availability
        }
        let result = StarGift.UniqueGift(
            id: resultId, giftId: base.giftId, title: title ?? base.title, number: number,
            slug: (self.sundaeRecipe ? GlassgramLocalStarGiftStore.sundaeCraftPrefix : "glassgram-craft-") + UUID().uuidString,
            owner: .peerId(self.peerId), attributes: attributes,
            availability: availability, giftAddress: nil, resellAmounts: nil, resellForTonOnly: false,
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
