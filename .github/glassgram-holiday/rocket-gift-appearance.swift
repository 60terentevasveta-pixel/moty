import Foundation
import UIKit
import TelegramCore

public enum GlassgramRocketGiftAppearance: String, CaseIterable {
    case original
    case mandarin
    case snow
    case gingerbread

    static let rocketId: Int64 = 5170564780938756245
    private static let settingsKey = "glassgram.gift.rocketAppearance"

    static var current: Self {
        return UserDefaults.standard.string(forKey: self.settingsKey).flatMap(Self.init(rawValue:)) ?? .original
    }

    private var title: String {
        switch self {
        case .original: return "Ракета"
        case .mandarin: return "Мишка с мандарином"
        case .snow: return "Снежный мишка"
        case .gingerbread: return "Мишка с пряником"
        }
    }

    public static func presentPicker(from presenter: UIViewController) {
        let picker = UIAlertController(title: "Вместо ракеты", message: "Выбрано: \(self.current.title)", preferredStyle: .alert)
        for appearance in Self.allCases {
            picker.addAction(UIAlertAction(title: appearance.title, style: .default, handler: { _ in
                UserDefaults.standard.set(appearance.rawValue, forKey: Self.settingsKey)
            }))
        }
        picker.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        presenter.present(picker, animated: true)
    }

    func animationFile(using engine: TelegramEngine) -> TelegramMediaFile? {
        let resourceName: String
        let id: Int64
        switch self {
        case .original:
            return nil
        case .mandarin:
            resourceName = "GlassgramRocketMandarinBear"
            id = -8_045_000_001
        case .snow:
            resourceName = "GlassgramWinterBear"
            id = -8_045_000_002
        case .gingerbread:
            resourceName = "GlassgramRocketGingerbreadBear"
            id = -8_045_000_003
        }
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        let resource = LocalFileMediaResource(fileId: id)
        engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: true)
        return TelegramMediaFile(
            fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: id),
            partialReference: nil,
            resource: resource,
            previewRepresentations: [],
            videoThumbnails: [],
            immediateThumbnailData: nil,
            mimeType: "application/x-tgsticker",
            size: Int64(data.count),
            attributes: [.FileName(fileName: url.lastPathComponent), .Sticker(displayText: "🎁", packReference: nil, maskData: nil)],
            alternativeRepresentations: []
        )
    }
}
