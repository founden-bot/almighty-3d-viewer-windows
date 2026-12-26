import StoreKit

/// What Apple sells here: Unlimited for good, and a character made from a picture, bought once for each one. The page is told the price, how a purchase stands, and Apple's signed record of it,
/// which almighty.you proves and turns into the pass (api/unlimited/app-store) or the character (api/ai-avatar/app-store).
/// A character's purchase stays open with Apple until the page says it is made, so one that was cut short comes back at the next start.
@MainActor final class Shop {
    private let id = "you.almighty.viewer.unlimited", character = "you.almighty.viewer.character"
    private let say: ([String: Any]) -> Void
    private var found: [String: Product] = [:]
    init(_ say: @escaping ([String: Any]) -> Void) { self.say = { Test.shop($0); say($0) } }

    /// Purchases that end outside the app: approved by a parent, or made on another device.
    func begin() { Task { for await bought in Transaction.updates { await take(bought) } } }

    /// What the page shows at its start: the price here, and the purchase this Apple Account already has.
    func tell() {
        say(["language": Locale.preferredLanguages.first ?? "en"])
        Task {
            if let price = await find(id)?.displayPrice { say(["price": price]) }
            _ = await earlier()
        }
        Task {
            if let price = await find(character)?.displayPrice { say(["product": "character", "price": price]) }
            for await open in Transaction.unfinished { if case .verified(let mine) = open, mine.productID == character { await take(open) } }
        }
    }
    func buy(_ what: String?) {
        let mine = what == "character" ? character : id, about: [String: Any] = what == "character" ? ["product": "character"] : [:]
        func stands(_ state: String) { say(about.merging(["state": state]) { $1 }) }
        Task {
            guard let product = await find(mine) else { return stands("failed") }
            do {
                switch try await product.purchase() {
                case .success(let bought): await take(bought)
                case .pending: stands("waiting")
                default: stands("idle")
                }
            } catch { stands("failed") }
        }
    }
    /// The page made the character this purchase pays for.
    func made(_ purchase: String) {
        Task { for await open in Transaction.unfinished { if case .verified(let mine) = open, mine.productID == character, String(mine.originalID) == purchase { await mine.finish() } } }
    }
    func restore() {
        Task {
            do { try await AppStore.sync() } catch StoreKitError.userCancelled { return say(["state": "idle"]) } catch { return say(["state": "failed"]) }
            if !(await earlier()) { say(["state": "none"]) }
        }
    }

    private func find(_ id: String) async -> Product? { if found[id] == nil { found[id] = try? await Product.products(for: [id]).first }; return found[id] }
    private func earlier() async -> Bool {
        guard let last = await Transaction.latest(for: id), case .verified(let mine) = last, mine.revocationDate == nil else { return false }
        say(["transaction": last.jwsRepresentation]); return true
    }
    private func take(_ bought: VerificationResult<Transaction>) async {
        guard case .verified(let mine) = bought else { return say(["state": "failed"]) }
        if mine.productID == character {
            if mine.revocationDate == nil { return say(["product": "character", "transaction": bought.jwsRepresentation]) }
            return await mine.finish()
        }
        if mine.revocationDate == nil { say(["transaction": bought.jwsRepresentation]) }
        await mine.finish()
    }
}
