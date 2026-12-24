import StoreKit

/// Unlimited for good, bought through Apple. The page is told the price, how a purchase stands, and Apple's signed record of it,
/// which almighty.you proves and turns into the pass (api/unlimited/app-store).
@MainActor final class Shop {
    private let id = "you.almighty.viewer.unlimited"
    private let say: ([String: Any]) -> Void
    private var product: Product?
    init(_ say: @escaping ([String: Any]) -> Void) { self.say = { Test.shop($0); say($0) } }

    /// Purchases that end outside the app: approved by a parent, or made on another device.
    func begin() { Task { for await bought in Transaction.updates { await take(bought) } } }

    /// What the page shows at its start: the price here, and the purchase this Apple Account already has.
    func tell() {
        Task {
            if let price = await find()?.displayPrice { say(["price": price]) }
            _ = await earlier()
        }
    }
    func buy() {
        Task {
            guard let product = await find() else { return say(["state": "failed"]) }
            do {
                switch try await product.purchase() {
                case .success(let bought): await take(bought)
                case .pending: say(["state": "waiting"])
                default: say(["state": "idle"])
                }
            } catch { say(["state": "failed"]) }
        }
    }
    func restore() {
        Task {
            do { try await AppStore.sync() } catch StoreKitError.userCancelled { return say(["state": "idle"]) } catch { return say(["state": "failed"]) }
            if !(await earlier()) { say(["state": "none"]) }
        }
    }

    private func find() async -> Product? { if product == nil { product = try? await Product.products(for: [id]).first }; return product }
    private func earlier() async -> Bool {
        guard let last = await Transaction.latest(for: id), case .verified(let mine) = last, mine.revocationDate == nil else { return false }
        say(["transaction": last.jwsRepresentation]); return true
    }
    private func take(_ bought: VerificationResult<Transaction>) async {
        guard case .verified(let mine) = bought else { return say(["state": "failed"]) }
        if mine.revocationDate == nil { say(["transaction": bought.jwsRepresentation]) }
        await mine.finish()
    }
}
