
public enum GlassgramGiftAppearance {
    public static let bouquetId: Int64 = 5170314324215857265
    public struct Sticker: Codable {
        public let id: Int64
        public let mimeType: String
        public let data: Data

        public init(mimeType: String, data: Data) {
            self.id = Int64.random(in: Int64.min ... (Int64.min / 2))
            self.mimeType = mimeType
            self.data = data
        }

        public func catalogueFile(using engine: TelegramEngine) -> TelegramMediaFile {
            let fileName: String
            switch self.mimeType {
            case "application/x-tgsticker": fileName = "Bouquet.tgs"
            case "video/webm": fileName = "Bouquet.webm"
            default: fileName = "Bouquet.webp"
            }
            let resource = LocalFileMediaResource(fileId: self.id)
            engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: self.data, synchronous: true)
            return TelegramMediaFile(
                fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: self.id),
                partialReference: nil,
                resource: resource,
                previewRepresentations: [],
                videoThumbnails: [],
                immediateThumbnailData: nil,
                mimeType: self.mimeType,
                size: Int64(self.data.count),
                attributes: [.FileName(fileName: fileName), .Sticker(displayText: "💐", packReference: nil, maskData: nil)],
                alternativeRepresentations: []
            )
        }
    }

    public enum Style {
        case original
        case winter
        case sticker(Sticker)
    }

    public static let catalogue: [(id: Int64, name: String, price: Int64)] = [
__GIFT_LIST__
    ]

    private static func key(_ accountId: Int64) -> String {
        return "glassgram.gift.appearance.\(accountId)"
    }

    public static func style(giftId: Int64, accountId: Int64) -> Style {
        let defaults = UserDefaults.standard
        let values = defaults.dictionary(forKey: self.key(accountId))
        if let value = values?[String(giftId)] as? Data {
            if value.isEmpty { return .original }
            if let sticker = try? JSONDecoder().decode(Sticker.self, from: value) { return .sticker(sticker) }
        } else if values?[String(giftId)] as? String == "winter" {
            return .winter
        }
        let winter = defaults.object(forKey: "glassgram.gift.winterModels") as? Bool ?? true
        return winter ? .winter : .original
    }

    @discardableResult
    public static func set(_ style: Style, giftId: Int64, accountId: Int64) -> Bool {
        let defaults = UserDefaults.standard
        let key = self.key(accountId)
        var values = defaults.dictionary(forKey: key) ?? [:]
        switch style {
        case .original:
            values[String(giftId)] = Data()
        case .winter:
            values[String(giftId)] = "winter"
        case let .sticker(sticker):
            guard let data = try? JSONEncoder().encode(sticker) else { return false }
            values[String(giftId)] = data
        }
        defaults.set(values, forKey: key)
        return true
    }

    public static func reset(accountId: Int64, winter: Bool) {
        let values: [String: Any] = Dictionary(uniqueKeysWithValues: self.catalogue.map { gift in
            (String(gift.id), winter ? "winter" as Any : Data() as Any)
        })
        UserDefaults.standard.set(values, forKey: self.key(accountId))
    }
}
