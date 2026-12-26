import Foundation

extension Product {
  public static func decode(_ data: Data, code: String) throws -> Food {
    guard let response = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let product = response["product"] as? [String: Any],
      let name = product["product_name"] as? String, !name.isEmpty
    else {
      throw URLError(.cannotParseResponse)
    }
    func number(_ value: Any?) -> Double? {
      if let value = value as? Double { return value }
      if let value = value as? String { return Double(value) }
      return nil
    }
    let flat = product["nutriments"] as? [String: Any] ?? [:]
    let nutrition = product["nutrition"] as? [String: Any]
    let aggregate = nutrition?["aggregated_set"] as? [String: Any]
    let details = aggregate?["nutrients"] as? [String: [String: Any]]
    func values(_ suffix: String) -> Nutrients? {
      func value(_ name: String) -> Double? {
        if let value = number(flat[name + "_" + suffix]) { return value }
        guard aggregate?["per"] as? String == suffix else { return nil }
        return number(details?[name]?["value"]) ?? number(details?[name]?["value_computed"])
      }
      guard let energy = value("energy-kcal"), let protein = value("proteins"),
        let carbs = value("carbohydrates"), let fat = value("fat")
      else { return nil }
      let result = Nutrients(energy, protein, carbs, fat)
      return result.valid ? result : nil
    }
    let package = number(product["product_quantity"])
    let unit = product["serving_quantity_unit"] as? String
    let packageUnit = product["product_quantity_unit"] as? String
    if let serving = number(product["serving_quantity"]), serving > 0,
      let unit, ["g", "ml"].contains(unit),
      let nutrients = values("serving") ?? values("100g")?.scaled(serving / 100)
    {
      return Food(
        id: code, name: name, nutrients: nutrients,
        package: packageUnit == unit ? package.map { $0 / serving } : nil,
        grams: unit == "g" ? serving : nil)
    }
    guard let nutrients = values("100g") else { throw URLError(.cannotParseResponse) }
    let measure = packageUnit == "ml" || unit == "ml" ? "ml" : "g"
    return Food(
      id: code, name: name, unit: measure, amount: 100, nutrients: nutrients,
      package: packageUnit == measure ? package : nil)
  }
}
