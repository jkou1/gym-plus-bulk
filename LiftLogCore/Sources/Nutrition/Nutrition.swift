import Foundation

public struct Nutrients: Codable, Sendable, Equatable {
  public var calories: Double
  public var protein: Double
  public var carbs: Double
  public var fat: Double
  public init(_ calories: Double = 0, _ protein: Double = 0, _ carbs: Double = 0, _ fat: Double = 0)
  {
    self.calories = calories
    self.protein = protein
    self.carbs = carbs
    self.fat = fat
  }
  public var values: [Double] { [calories, protein, carbs, fat] }
  public var valid: Bool { values.allSatisfy { $0.isFinite && $0 >= 0 && $0 < 100000 } }
  public static func + (a: Self, b: Self) -> Self {
    Self(a.calories + b.calories, a.protein + b.protein, a.carbs + b.carbs, a.fat + b.fat)
  }
  public func scaled(_ factor: Double) -> Self {
    Self(calories * factor, protein * factor, carbs * factor, fat * factor)
  }
}

public struct Food: Codable, Identifiable, Sendable {
  public var id: String
  public var name: String
  public var unit: String
  public var amount: Double
  public var nutrients: Nutrients
  public var package: Double?
  public var grams: Double?
  public init(
    id: String = UUID().uuidString, name: String, unit: String = "serving",
    amount: Double = 1, nutrients: Nutrients, package: Double? = nil, grams: Double? = nil
  ) {
    self.id = id
    self.name = name
    self.unit = unit
    self.amount = amount
    self.nutrients = nutrients
    self.package = package
    self.grams = grams
  }
  public func portion(_ quantity: Double) -> Nutrients { nutrients.scaled(quantity / amount) }
}

public struct Entry: Identifiable, Codable, Sendable {
  public var id = UUID()
  public var date: Date
  public var meal: String
  public var food: Food
  public var quantity: Double
  public var total: Nutrients { food.portion(quantity) }
  public init(date: Date, meal: String, food: Food, quantity: Double) {
    self.date = date
    self.meal = meal
    self.food = food
    self.quantity = quantity
  }
}

public struct Weight: Identifiable, Codable, Sendable {
  public var id: UUID
  public var date: Date
  public var kg: Double
  public var imported: Bool
  public init(id: UUID = UUID(), date: Date, kg: Double, imported: Bool = false) {
    self.id = id
    self.date = date
    self.kg = kg
    self.imported = imported
  }
}

public struct Profile: Codable, Sendable {
  public var kg = 0.0
  public var cm = 0.0
  public var age = 0
  public var male = true
  public var activity = 1.55
  public var weeklyKG = 0.15
  public init() {}
  public var valid: Bool {
    (18...100).contains(age) && (30...350).contains(kg) && (100...250).contains(cm)
      && (0.01...0.5).contains(weeklyKG) && (1.2...2).contains(activity)
  }
  public var estimate: Nutrients {
    let resting = 10 * kg + 6.25 * cm - 5 * Double(age) + (male ? 5 : -161)
    let calories = (resting * activity + weeklyKG * 7700 / 7).rounded()
    let protein = (1.8 * kg).rounded()
    let fat = (calories * 0.25 / 9).rounded()
    let carbs = ((calories - protein * 4 - fat * 9) / 4).rounded()
    return Nutrients(calories, protein, carbs, fat)
  }
}

public struct Target: Identifiable, Codable, Sendable {
  public var id = UUID()
  public var date: Date
  public var profile: Profile
  public var values: Nutrients
  public init(date: Date, profile: Profile, values: Nutrients) {
    self.date = date
    self.profile = profile
    self.values = values
  }
}

public struct Trend: Sendable {
  public var average: Double?
  public var change: Double?
  public var suggestion: Nutrients?
  public var intake: Double?
  public var daysLogged: Int
  public var weighInDays: [Int]
  public init(
    weights: [Weight], entries: [Entry], target: Target?, today: Date, calendar: Calendar = .current
  ) {
    let start = calendar.startOfDay(for: today)
    func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: start)! }
    func mean(_ first: Int) -> Double? {
      let records = weights.filter { $0.date >= day(first) && $0.date < day(first + 7) }
      let days = Dictionary(grouping: records) { calendar.startOfDay(for: $0.date) }
      guard !days.isEmpty else { return nil }
      return days.values.reduce(0) { $0 + $1.map(\.kg).reduce(0, +) / Double($1.count) }
        / Double(days.count)
    }
    average = mean(-7)
    let prev = mean(-14)
    if let average, let prev { change = average - prev }
    let meals = Dictionary(grouping: entries.filter { $0.date >= day(-14) && $0.date < start }) {
      calendar.startOfDay(for: $0.date)
    }
    daysLogged = meals.count
    let days = Set(weights.map { calendar.startOfDay(for: $0.date) })
    weighInDays = [
      (-14 ..< -7).filter { days.contains(day($0)) }.count,
      (-7..<0).filter { days.contains(day($0)) }.count
    ]
    guard !meals.isEmpty else { return }
    let calories =
      meals.values.flatMap { $0 }.reduce(0) { $0 + $1.total.calories } / Double(meals.count)
    intake = calories
    guard let target, target.date <= day(-14), let change, meals.count >= 10,
      weighInDays.allSatisfy({ $0 >= 3 }),
      abs(calories - target.values.calories) <= target.values.calories * 0.1
    else { return }
    let gap = target.profile.weeklyKG - change
    guard abs(gap) > 0.1 else { return }
    let adjustment = gap > 0 ? 100.0 : -100.0
    let next = target.values + Nutrients(adjustment, 0, adjustment / 4, 0)
    if next.valid && next.calories >= 1500 { suggestion = next }
  }
}

public enum Product {
  public static func code(_ raw: String) -> String? {
    var digits = raw
    if let url = URL(string: raw), ["https", "http"].contains(url.scheme ?? "") {
      let parts = url.pathComponents
      guard let i = parts.firstIndex(of: "01"), parts.indices.contains(i + 1) else { return nil }
      digits = parts[i + 1]
      guard digits.count == 14 else { return nil }
    } else if raw.hasPrefix("(01)") {
      digits = String(raw.dropFirst(4).prefix(14))
      guard digits.count == 14 else { return nil }
    }
    guard [8, 12, 13, 14].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isNumber })
    else { return nil }
    let sum = digits.reversed().enumerated().reduce(0) {
      $0 + $1.element.wholeNumberValue! * ($1.offset.isMultiple(of: 2) ? 1 : 3)
    }
    guard sum.isMultiple(of: 10) else { return nil }
    while digits.first == "0" && digits.count > 8 { digits.removeFirst() }
    return digits
  }
}
