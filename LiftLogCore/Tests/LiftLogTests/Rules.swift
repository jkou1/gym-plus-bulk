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

@Test func fullCycleWithRecovery() throws {
  var journal = Journal()
  let time = Date(timeIntervalSince1970: 1_800_000_000)
  let lifts = journal.program.next.lifts
  let first = lifts[0]
  journal.recent[first.id] = [WorkSet(weight: 20, reps: first.high)]
  let order = ["Upper 1", "Lower 1", "Upper 2", "Lower 2"]
  for (i, day) in order.enumerated() {
    let start = time.addingTimeInterval(Double(i) * 86400)
    var session = Session(journal.program, prior: journal.previous, start: start)
    #expect(session.day == day)
    if i == 0 {
      #expect(session.exercises[0].sets[0].weight == 25)
      #expect(session.volume == 0)
      session.exercises[0].sets[0].reps = 12
      session.log(0, set: 0, at: start)
      let rest = session.restUntil
      session.adjustRest(1, seconds: 120, at: start)
      #expect(session.restUntil == rest)
      session.adjustRest(0, seconds: 105, at: start)
      #expect(session.restUntil == start.addingTimeInterval(105))
      session.exercises[1].note = "Busy station"
      let alternative = Lift("Bench press", .chest, 3, 8, 10)
      session.substitute(1, with: alternative, previous: [])
      #expect(session.exercises[1].originalLift?.id == lifts[1].id)
      #expect(session.exercises[1].originalLift?.rest == 120)
      #expect(session.exercises[1].note == "Busy station")
      for j in 0..<3 {
        session.exercises[1].sets[j].weight = 100
        session.log(1, set: j, at: start)
      }
      #expect(session.muscleSets[.chest] == 3)
      #expect(session.volume == 2700)
      journal.active = session
      let file = try Vault.seal(journal, password: "test password")
      journal = try Vault.unseal(file, password: "test password")
      journal = try Vault.unseal(file, password: "test password")
      session = try #require(journal.active)
      #expect(session.exercises[0].logged.count == 1)
      #expect(session.exercises[0].logged[0].reps == 12)
      #expect(session.volume == 2700)
    }
    for j in session.exercises.indices {
      session.mark(j, done: true, at: start.addingTimeInterval(4200))
    }
    session.exercises[0].note = "Correction"
    #expect(session.deadline == start.addingTimeInterval(6000))
    session.mark(0, done: false, at: start.addingTimeInterval(4800))
    #expect(session.deadline == nil)
    session.mark(0, done: true, at: start.addingTimeInterval(5100))
    journal.active = session
    journal.finish(now: start.addingTimeInterval(10800))
    journal.finish(now: start.addingTimeInterval(10800))
    #expect(journal.history.count == i + 1)
    #expect(journal.history.last?.end == start.addingTimeInterval(5100))
  }
  #expect(journal.program.week == 2)
  #expect(journal.program.next.name == "Upper 1")
  #expect(journal.previous[first.id]?.first?.reps == 12)
  #expect(journal.program.next.lifts[1] == lifts[1])
  #expect(journal.history.flatMap(\.exercises).flatMap(\.logged).count == 4)
  #expect(journal.valid)
}

@Test func editedWeekAndPastedPrescriptions() throws {
  let lifts = try Day.parseLifts("Bench press, chest, 3, 8–10, 7-9\nSissy squat, quads, 2, 1+, 10")
  #expect(lifts[0].high == 10 && lifts[0].effort == 7)
  #expect(lifts[1].openEnded)
  #expect(throws: Day.InvalidExercise.self) { try Day.parseLifts("Bench, chest, 3, 10-8, 8") }
  #expect(throws: Day.InvalidExercise.self) { try Day.parseLifts("Bench, chest, 3, 8, 8\nBENCH, chest, 1, 8, 8") }
  var plan = Program.library[0]
  let edited = Day("Upper 1", lifts)
  plan.save(edited, at: 0, week: 2, asDefault: false)
  plan.save(plan.days[1], at: 1, week: 3, asDefault: false)
  let replacement = Day("Upper 1", [Lift("Cable row", .back)])
  plan.save(replacement, at: 0, week: 1, asDefault: true)
  #expect(plan.overrides[2]?[0] == edited)
  #expect(plan.overrides[3]?[0] == replacement)
}

@Test func sparseIntake() {
  let now = Date()
  let food = Food(name: "Yogurt", nutrients: Nutrients(150, 15, 18, 2))
  let meals = [Entry(date: now.addingTimeInterval(-86400), meal: "Lunch", food: food, quantity: 2)]
  let trend = Trend(weights: [], entries: meals, target: nil, today: now)
  #expect(trend.intake == 300)
  #expect(trend.daysLogged == 1)
  #expect(trend.suggestion == nil)
  #expect(meals.first?.total == Nutrients(300, 30, 36, 4))
}

@Test func programOrderAndProgression() {
  let orders = [
    ["Upper 1", "Lower 1", "Upper 2", "Lower 2"],
    ["Upper 1", "Lower 1", "Upper 2", "Lower 2"],
    ["Lower 1", "Upper 1", "Lower 2", "Upper 2"],
    ["Lower 1", "Upper 1", "Lower 2", "Upper 2"],
    ["Push", "Pull", "Legs", "Upper", "Lower"]
  ]
  #expect(Program.library.map { $0.days.map(\.name) } == orders)
  let lift = Lift("Bench", .chest, 1, 8, 10)
  for reps in 8...9 {
    let prior = [WorkSet(weight: 135, reps: reps)]
    #expect(Exercise(lift, previous: prior).sets[0].reps == reps + 1)
    let hard = [WorkSet(weight: 135, reps: reps, rpe: 10)]
    #expect(Exercise(lift, previous: hard).sets[0].reps == reps)
  }
}
