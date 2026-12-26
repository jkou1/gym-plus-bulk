import Nutrition
import SwiftUI
import Vision
import VisionKit

struct Scanner: UIViewControllerRepresentable {
  let found: (String) -> Void
  let unavailable: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(found) }

  func makeUIViewController(context: Context) -> DataScannerViewController {
    let controller = DataScannerViewController(
      recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .qr])],
      qualityLevel: .balanced, recognizesMultipleItems: false,
      isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true
    )
    controller.delegate = context.coordinator
    do {
      try controller.startScanning()
    } catch {
      Task { @MainActor in unavailable() }
    }
    return controller
  }

  func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}
  static func dismantleUIViewController(
    _ controller: DataScannerViewController, coordinator: Coordinator
  ) {
    controller.stopScanning()
  }

  final class Coordinator: NSObject, DataScannerViewControllerDelegate {
    let found: (String) -> Void
    var delivered = false
    init(_ found: @escaping (String) -> Void) { self.found = found }
    func dataScanner(
      _ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
      allItems: [RecognizedItem]
    ) {
      guard !delivered, case .barcode(let code) = addedItems.first,
        let raw = code.payloadStringValue
      else { return }
      delivered = true
      scanner.stopScanning()
      found(raw)
    }
  }
}

enum Catalog {
  struct Row: Decodable {
    let id: String
    let name: String
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
  }
  static let foods: [Food] = {
    guard let path = Bundle.main.url(forResource: "Foods", withExtension: "json"),
      let data = try? Data(contentsOf: path),
      let rows = try? JSONDecoder().decode([Row].self, from: data)
    else { return [] }
    return rows.map {
      Food(
        id: "USDA-" + $0.id, name: $0.name, unit: "g", amount: 100,
        nutrients: Nutrients($0.calories, $0.protein, $0.carbs, $0.fat))
    }
  }()

  static func lookup(_ code: String) async throws -> Food {
    let url = URL(
      string:
        "https://world.openfoodfacts.org/api/v3/product/\(code)?fields=product_name,nutrition,nutriments,serving_quantity,serving_quantity_unit,product_quantity,product_quantity_unit"
    )!
    var request = URLRequest(url: url, timeoutInterval: 12)
    request.setValue(
      "LiftLog/1.0 (personal iPhone nutrition tracker)", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession.shared.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw URLError(.badServerResponse)
    }
    return try Product.decode(data, code: code)
  }
}
