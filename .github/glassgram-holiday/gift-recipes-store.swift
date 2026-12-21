public struct GlassgramGiftRecipe: Codable {
    public enum Kind: String, Codable, Hashable {
        case upgrade, craft, collectibleCraft
    }

    public enum Pattern: String, Codable, CaseIterable {
        case spark = "Spark"
        case heart = "Heart"
        case santaHat = "Santa Hat"

        var resource: String {
            switch self {
            case .spark: return "GlassgramHeartSpark"
            case .heart: return "GlassgramHeart4"
            case .santaHat: return "GlassgramSantaHat"
            }
        }

        var mediaId: Int64 {
            switch self {
            case .spark: return -915004
            case .heart: return -915002
            case .santaHat: return -915041
            }
        }
    }

    public let kind: Kind
    public let giftId: Int64
    public let giftName: String
    public let count: Int
    public let modelName: String
    public let backdropName: String
    public let backdropColor: Int32
    public let pattern: Pattern
    public let sticker: Data
    public let mediaId: Int64

    public init(kind: Kind, giftId: Int64, giftName: String, count: Int, modelName: String, backdropName: String, backdropColor: Int32, pattern: Pattern, sticker: Data) {
        self.kind = kind
        self.giftId = giftId
        self.giftName = giftName
        self.count = count
        self.modelName = modelName
        self.backdropName = backdropName
        self.backdropColor = backdropColor
        self.pattern = pattern
        self.sticker = sticker
        self.mediaId = Int64.random(in: -8_000_000_000_000 ... -1_000_000_000_000)
    }

    public static let craftIngredientPrefix = "glassgram-seasonal-recipe-"

    public var isCraft: Bool { self.kind != .upgrade }

    public var ingredientPrefix: String { Self.craftIngredientPrefix + String(self.giftId) + "-" }

    public static func recipes(accountId: EnginePeer.Id) -> [Self] {
        guard let data = UserDefaults.standard.data(forKey: self.key(accountId)) else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }

    public static func recipe(_ kind: Kind, giftId: Int64, accountId: EnginePeer.Id) -> Self? {
        self.recipes(accountId: accountId).first { $0.kind == kind && $0.giftId == giftId }
    }

    public static func set(_ recipe: Self?, kind: Kind, giftId: Int64, accountId: EnginePeer.Id) -> Bool {
        var recipes = self.recipes(accountId: accountId).filter { $0.kind != kind || $0.giftId != giftId }
        if let recipe {
            guard recipe.kind == kind, recipe.giftId == giftId, (1...4).contains(recipe.count),
                  !recipe.modelName.isEmpty, !recipe.backdropName.isEmpty, (1...256_000).contains(recipe.sticker.count) else { return false }
            recipes.insert(recipe, at: 0)
        }
        guard let data = try? JSONEncoder().encode(recipes) else { return false }
        UserDefaults.standard.set(data, forKey: self.key(accountId))
        return true
    }

    private static func key(_ accountId: EnginePeer.Id) -> String {
        "glassgram.giftRecipes." + String(accountId.toInt64())
    }

    public func attributes(account: Account) -> [StarGift.UniqueGift.Attribute]? {
        guard let url = Bundle.main.url(forResource: self.pattern.resource, withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else { return nil }
        let model = GlassgramLocalStarGiftStore.heartMedia(account: account, data: self.sticker, name: "CustomGift.tgs", ext: "tgs", id: self.mediaId)
        let pattern = GlassgramLocalStarGiftStore.heartMedia(account: account, data: data, name: url.lastPathComponent, ext: "tgs", id: self.pattern.mediaId)
        let color = self.backdropColor
        let outer = ((color >> 1) & 0x7f7f7f)
        return [
            .model(name: self.modelName, file: model, rarity: self.isCraft ? .legendary : .permille(2), crafted: self.isCraft),
            .backdrop(name: self.backdropName, id: Int32(truncatingIfNeeded: self.mediaId), innerColor: color, outerColor: outer, patternColor: 0x999999, textColor: 0xffffff, rarity: .permille(10)),
            .pattern(name: self.pattern.rawValue, file: pattern, rarity: .permille(5))
        ]
    }
}
