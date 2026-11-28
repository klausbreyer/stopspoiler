import Foundation
import UniformTypeIdentifiers

final class ContentBlocker: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        do {
            let rules = try SafariRules.current()
            let item = NSExtensionItem()
            item.attachments = [NSItemProvider(item: rules as NSData, typeIdentifier: UTType.json.identifier)]
            context.completeRequest(returningItems: [item])
        } catch { context.cancelRequest(withError: error) }
    }
}
