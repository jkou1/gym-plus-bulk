import Foundation
import JournalKit
import Nutrition
import Testing
import Training

@Test func progression() {
  let lift = Lift("Bench", .chest, 3, 8, 10)
  let prior = Array(repeating: WorkSet(weight: 135, reps: 10), count: 3)
  let next = Exercise(lift, previous: prior)
  #expect(next.sets.allSatisfy { $0.weight == 140 && $0.reps == 8 && !$0.logged })
  #expect(Exercise(lift, previous: Array(prior.prefix(2))).sets[0].weight == 135)
  var hard = prior
  hard[2].rpe = 10
  #expect(Exercise(lift, previous: hard).sets[0].weight == 135)
}

@Test func completion() throws {
  let start = Date(timeIntervalSince1970: 10000)
  var session = Session(Program.library[0], prior: [:], start: start)
  session.log(0, set: 0, at: start)
  #expect(session.restUntil == start.addingTimeInterval(90))
  let result = session.finish(at: start.addingTimeInterval(9000))
  #expect(!result)
  for i in session.exercises.indices { session.mark(i, done: true, at: start) }
  #expect(session.deadline == start.addingTimeInterval(1800))
  session.exercises[0].sets[0].weight = 100
  session.exercises[0].sets[0].reps = 8
  #expect(session.volume == 800)
  #expect(session.deadline == start.addingTimeInterval(1800))
  session.addSet(0)
  #expect(session.deadline == nil)
  session.mark(0, done: true, at: start.addingTimeInterval(600))
  var restored = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session))
  let secondResult = restored.finish(at: start.addingTimeInterval(2399))
  #expect(!secondResult)
  let thirdResult = restored.finish(at: start.addingTimeInterval(2400))
  #expect(thirdResult)
  #expect(restored.end == start.addingTimeInterval(600))
  let finalResult = restored.finish(manual: true)
  #expect(!finalResult)
}

@Test func programs() {
  for var p in Program.library {
    let days = p.days.count
    for _ in 0..<days { p.advance() }
    #expect(p.index == 0 && p.week == 2)
  }
}

@Test func portions() {
  let yogurt = Food(name: "Yogurt", nutrients: Nutrients(150, 15, 18, 2))
  #expect(yogurt.portion(2) == Nutrients(300, 30, 36, 4))
  #expect(Product.code("https://example.com/01/09506000134352") == "9506000134352")
  #expect(Product.code("9506000134352") == "9506000134352")
  #expect(Product.code("https://example.com/promo") == nil)
  #expect(Product.code("9506000134353") == nil)
}

@Test func sparseWeights() {
  let now = Date()
  let target = Target(
    date: now.addingTimeInterval(-20 * 86400), profile: Profile(),
    values: Nutrients(2500, 150, 300, 80))
  let weights = [
    Weight(date: now.addingTimeInterval(-10 * 86400), kg: 75),
    Weight(date: now.addingTimeInterval(-2 * 86400), kg: 75),
  ]
  #expect(Trend(weights: weights, entries: [], target: target, today: now).suggestion == nil)
}

@Test func backupRoundTrip() throws {
  var journal = Journal()
  journal.active = Session(journal.program, prior: [:])
  journal.active?.log(0, set: 0)
  journal.entries = [
    Entry(
      date: Date(), meal: "Lunch", food: Food(name: "Rice", nutrients: Nutrients(130, 3, 28, 0)),
      quantity: 2)
  ]
  journal.weights = [Weight(date: Date(), kg: 75), Weight(date: Date(), kg: 74, imported: true)]
  let password = "Test only 123"
  let data = try Vault.seal(journal, password: password)
  let copy = try Vault.unseal(data, password: password)
  #expect(copy.active?.id == journal.active?.id)
  #expect(copy.active?.exercises.first?.logged.count == 1)
  #expect(copy.weights.count == 1)
  #expect(copy.entries.first?.total.calories == 260)
  #expect(throws: (any Error).self) { try Vault.unseal(data, password: "incorrect") }
  var damaged = data
  damaged[damaged.count - 1] ^= 1
  #expect(throws: (any Error).self) { try Vault.unseal(damaged, password: password) }
}

@Test func sessionAdvancesExactlyOnce() {
  var state = Journal()
  state.active = Session(state.program, prior: [:])
  state.active?.log(0, set: 0)
  state.finish(manual: true)
  state.finish(manual: true)
  #expect(state.history.count == 1)
  #expect(state.program.index == 1)
  #expect(state.previous.count == 1)
  #expect(state.valid)
}

@Test func adjustmentsRequireEvidence() {
  let today = Date()
  let target = Target(
    date: today.addingTimeInterval(-21 * 86400), profile: Profile(),
    values: Nutrients(2500, 150, 300, 80))
  let food = Food(name: "Day", nutrients: target.values)
  let dates = (1...14).map { Calendar.current.date(byAdding: .day, value: -$0, to: today)! }
  let weights = dates.map { Weight(date: $0, kg: 75) }
  let entries = dates.map { Entry(date: $0, meal: "Lunch", food: food, quantity: 1) }
  let trend = Trend(weights: weights, entries: entries, target: target, today: today)
  #expect(trend.suggestion?.calories == 2600)
  #expect(trend.suggestion?.carbs == 325)
  #expect(target.values.calories == 2500)
}

@Test func productServing() throws {
  let response = """
    {"product":{"product_name":"Shake","product_quantity":500,"product_quantity_unit":"ml",
      "serving_quantity":"250","serving_quantity_unit":"ml",
      "nutriments":{"energy-kcal_100g":64,"proteins_100g":10,"carbohydrates_100g":2.4,"fat_100g":1.6}}}
    """
  let food = try Product.decode(Data(response.utf8), code: "example")
  #expect(food.package == 2)
  #expect(food.portion(2) == Nutrients(320, 50, 12, 8))
  #expect(throws: (any Error).self) { try Product.decode(Data("{}".utf8), code: "example") }
}
