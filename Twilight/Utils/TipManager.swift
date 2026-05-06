import StoreKit

class TipManager: ObservableObject {
  @Published var products: [Product] = []
  @Published var purchasedProductIDs = Set<String>()
  @Published var purchaseError: String?

  @Published var loadingProducts = false
  @Published var loadingTip = false

  static let donationProductID = "studio.orbitlabs.twilight.tip.developer.support"

  private let productID = TipManager.donationProductID

  private var donationProduct: Product? {
    products.first { $0.id == productID }
  }

  // Computed property to check if tip has been purchased
  var hasPurchasedTip: Bool {
    return purchasedProductIDs.contains(productID)
  }

  init() {
    Task {
      await loadProducts()
      await setupTransactionListener()
    }
  }

  @MainActor
  private func setupTransactionListener() async {
    // Start a transaction listener as soon as the app launches
    let updates = Transaction.updates
    for await result in updates {
      do {
        switch result {
        case .verified(let transaction):
          // Handle a verified transaction
          await handleVerifiedTransaction(transaction)
        case .unverified(let transaction, let error):
          // Log the unverified transaction for debugging
          purchaseError =
            "Verification failed: \(error.localizedDescription)"
          print(
            "Unverified transaction: \(transaction.id), Error: \(error)"
          )
        }
      }
    }
  }

  @MainActor
  private func handleVerifiedTransaction(_ transaction: Transaction) async {
    guard transaction.productID == productID else { return }

    // Add the purchased product identifier to the purchased set
    purchasedProductIDs.insert(transaction.productID)

    // Clear any previous error since the purchase was successful
    purchaseError = nil

    // Always finish a transaction once you've delivered the content
    await transaction.finish()

    // Update any UI or app state based on the purchase
    NotificationCenter.default.post(
      name: NSNotification.Name("PurchaseSuccessful"),
      object: nil
    )
  }

  @MainActor
  func loadProducts() async {
    loadingProducts = true
    defer { loadingProducts = false }

    do {
      // Request products from the App Store
      products = try await Product.products(for: [productID])

      // Check current entitlements
      await checkEntitlements()

      if products.isEmpty {
        purchaseError =
          "Donation product is not available. Confirm \(productID) exists in App Store Connect and is cleared for sale."
      }

      // Debug logging
      print(
        "Available products: \(products.map { $0.id }.joined(separator: ", "))"
      )
    } catch {
      purchaseError =
        "Failed to load products: \(error.localizedDescription)"
      print("Product loading error: \(error)")
    }
  }

  @MainActor
  private func checkEntitlements() async {
    // Verify existing purchases
    for await result in Transaction.currentEntitlements {
      switch result {
      case .verified(let transaction):
        if transaction.productID == productID {
          purchasedProductIDs.insert(transaction.productID)
        }
      case .unverified:
        continue
      }
    }
  }

  @MainActor
  func purchase() async throws {
    guard let product = donationProduct else {
      throw StoreError.noProduct
    }

    // Begin a purchase
    let result = try await product.purchase()

    switch result {
    case .success(let verificationResult):
      switch verificationResult {
      case .verified(let transaction):
        // Handle successful purchase
        purchasedProductIDs.insert(transaction.productID)
        purchaseError = nil  // Clear error on successful purchase
        Task {
          await transaction.finish()
        }
      case .unverified(_, let error):
        purchaseError =
          "Purchase verification failed: \(error.localizedDescription)"
      }
    case .userCancelled:
      purchaseError = nil
    case .pending:
      purchaseError = "Purchase is pending"
    @unknown default:
      purchaseError = "Unknown purchase result"
    }
  }

  @MainActor
  func restorePurchases() {
    Task {
      loadingTip = true
      purchaseError = nil

      do {
        try await AppStore.sync()
        await checkEntitlements()

        if !hasPurchasedTip {
          purchaseError = "No previous donation was found for this Apple ID."
        }
      } catch {
        purchaseError = "Restore failed: \(error.localizedDescription)"
      }

      loadingTip = false
    }
  }

  @MainActor
  func tip() {
    Task {
      loadingTip = true
      purchaseError = nil  // Clear any previous error

      do {
        if donationProduct == nil {
          await loadProducts()
        }

        try await purchase()
      } catch StoreError.noProduct {
        purchaseError =
          "Donation product is not available. Confirm \(productID) exists in App Store Connect and is cleared for sale."
      } catch {
        purchaseError = "Purchase failed: \(error.localizedDescription)"
      }

      loadingTip = false
    }
  }
}

enum StoreError: Error {
  case noProduct
}
