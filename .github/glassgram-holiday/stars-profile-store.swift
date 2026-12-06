public enum GlassgramLocalStarGiftStore {
    private static func key(_ peerId: EnginePeer.Id) -> String {
        return "glassgram.localStarGifts.\(peerId.toInt64())"
    }

    public static func gifts(peerId: EnginePeer.Id) -> [StarGift.Gift] {
        guard let data = UserDefaults.standard.data(forKey: self.key(peerId)) else { return [] }
        return (try? JSONDecoder().decode([StarGift.Gift].self, from: data)) ?? []
    }

    @discardableResult
    public static func add(_ gift: StarGift.Gift, peerId: EnginePeer.Id) -> Bool {
        let previous = self.gifts(peerId: peerId)
        if previous.contains(where: { $0.id == gift.id }) { return true }
        guard let data = try? JSONEncoder().encode([gift] + previous) else { return false }
        UserDefaults.standard.set(data, forKey: self.key(peerId))
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        return true
    }
}
