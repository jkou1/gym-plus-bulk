import Foundation

public enum Muscle: String, Codable, CaseIterable, Identifiable, Sendable {
  case chest, shoulders, biceps, triceps, back, abs, quads, hamstrings, glutes, calves
  public var id: String { rawValue }
}

public struct Lift: Codable, Identifiable, Sendable, Equatable {
  public var id: String { name.lowercased() }
  public var name: String
  public var muscle: Muscle
  public var sets: Int
  public var low: Int
  public var high: Int
  public var effort: Int
  public var maxEffort: Int
  public var rest = 90
  public var increment = 5.0
  public var openEnded = false

  public init(
    _ name: String, _ muscle: Muscle, _ sets: Int = 3, _ low: Int = 8,
    _ high: Int = 12, _ effort: Int = 8, _ maxEffort: Int = 9
  ) {
    self.name = name
    self.muscle = muscle
    self.sets = sets
    self.low = low
    self.high = high
    self.effort = effort
    self.maxEffort = maxEffort
  }
}

public struct Day: Codable, Identifiable, Sendable, Equatable {
  public var id: String { name }
  public var name: String
  public var lifts: [Lift]
  public init(_ name: String, _ lifts: [Lift]) {
    self.name = name
    self.lifts = lifts
  }
}

extension Day {
  public struct InvalidExercise: LocalizedError {
    let line: Int
    public var errorDescription: String? {
      "Check line \(line). Use a unique name, a listed muscle, 1–20 sets, 1–100 reps and RPE 1–10."
    }
  }

  public static func parseLifts(_ input: String) throws -> [Lift] {
    var lifts: [Lift] = []
    var names = Set<String>()
    let lines = input.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
    for (offset, raw) in lines.enumerated() {
      if raw.trimmingCharacters(in: .whitespaces).isEmpty { continue }
      let fields = raw.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
      guard fields.count == 5, !fields[0].isEmpty, names.insert(fields[0].lowercased()).inserted,
        let muscle = Muscle(rawValue: fields[1].lowercased()),
        let sets = Int(fields[2]), (1...20).contains(sets),
        let reps = range(fields[3], maximum: 100, openEnded: true),
        let effort = range(fields[4], maximum: 10, openEnded: false)
      else { throw InvalidExercise(line: offset + 1) }
      var lift = Lift(fields[0], muscle, sets, reps.lowerBound, reps.upperBound,
                      effort.lowerBound, effort.upperBound)
      lift.openEnded = fields[3].hasSuffix("+")
      lifts.append(lift)
    }
    return lifts
  }

  private static func range(_ text: String, maximum: Int, openEnded: Bool) -> ClosedRange<Int>? {
    let value = text.replacingOccurrences(of: "–", with: "-")
    if openEnded, value.hasSuffix("+"), let low = Int(value.dropLast()), (1...maximum).contains(low) {
      return low...low
    }
    let ends = value.components(separatedBy: "-").map { $0.trimmingCharacters(in: .whitespaces) }
    guard ends.count <= 2, let low = Int(ends[0]), let high = Int(ends[ends.count - 1]),
          low > 0, low <= high, high <= maximum else { return nil }
    return low...high
  }
}

public struct Program: Codable, Identifiable, Sendable {
  public var id: String { name }
  public var name: String
  public var days: [Day]
  public var week = 1
  public var index = 0
  public var overrides: [Int: [Day]] = [:]
  public var activeDays: [Day] { overrides[week] ?? days }

  // Preserve existing week overrides while applying the new default to unedited days.
  public mutating func save(_ day: Day, at index: Int, week: Int, asDefault: Bool) {
    var schedule = overrides[week] ?? days
    schedule[index] = day
    overrides[week] = schedule
    if asDefault {
      let old = days[index]
      days[index] = day
      for other in overrides.keys where other != week && overrides[other]?[index] == old {
        overrides[other]?[index] = day
      }
    }
  }
  public var next: Day { activeDays[index] }

  public mutating func advance() {
    index += 1
    if index == days.count {
      index = 0
      week += 1
    }
  }

  public static var library: [Program] {
    let arms = Day(
      "Upper 1",
      [
        Lift("Seated dumbbell front raise", .shoulders, 1, 10, 15, 10, 10),
        Lift("Seated anterior delt press", .shoulders, 3, 6, 10, 7, 10),
        Lift("Standing cable lateral raise", .shoulders, 3, 10, 17, 8, 10),
        Lift("Overhead cable triceps extension", .triceps, 3, 10, 15, 10, 10),
        Lift("Prone dumbbell rear delt fly", .shoulders, 1, 10, 15, 10, 10),
        Lift("Prone cable rear delt row", .shoulders, 3, 6, 10, 7, 10),
        Lift("Standing cable curl", .biceps, 3, 10, 17, 10, 10),
      ])
    let torso = Day(
      "Upper 2",
      [
        Lift("Dumbbell bench press", .chest, 2, 6, 10, 7, 10),
        Lift("Lat-focused cable row", .back, 2, 6, 10, 7, 10),
        Lift("Incline dumbbell press", .chest, 2, 6, 10, 7, 10),
        Lift("Neutral grip pulldown", .back, 2, 6, 10, 7, 10),
        Lift("Cable triceps extension", .triceps, 2, 10, 15, 10, 10),
        Lift("Cable hammer curl", .biceps, 2, 10, 15, 10, 10),
      ])
    let posterior = Day(
      "Lower 1",
      [
        Lift("Barbell glute bridge", .glutes, 1, 10, 15, 10, 10),
        Lift("Romanian deadlift", .hamstrings, 2, 6, 10, 7, 8),
        Lift("Hip-focused leg press", .glutes, 2, 6, 10, 7, 9),
        Lift("Seated leg curl", .hamstrings, 2, 6, 10, 8, 10),
        Lift("Seated calf raise", .calves, 2, 6, 10, 8, 10),
      ])
    var squat = Lift("Sissy squat", .quads, 2, 1, 1, 9, 10)
    squat.openEnded = true
    let quads = Day(
      "Lower 2",
      [
        Lift("Quad-focused leg press", .quads, 2, 6, 10, 7, 9),
        Lift("Leg extension", .quads, 2, 10, 15, 10, 10), squat,
        Lift("Standing dumbbell lateral raise", .shoulders, 3, 10, 15, 10, 10),
        Lift("Straight leg calf raise", .calves, 2, 6, 10, 7, 9),
        Lift("Cable crunch", .abs, 2, 6, 10, 7, 9),
      ])
    func numbered(_ day: Day, _ name: String) -> Day { Day(name, day.lifts) }
    var upper = numbered(torso, "Upper 1")
    upper.lifts[0].sets = 3
    upper.lifts[1].sets = 3
    upper.lifts[2].sets = 3
    upper.lifts[3].sets = 3
    let second = numbered(arms, "Upper 2")
    var legs = numbered(quads, "Lower 1")
    legs.lifts[0].sets = 3
    legs.lifts[1].sets = 3
    let hips = numbered(posterior, "Lower 2")
    var gluteFocus = posterior
    gluteFocus.lifts[0].sets = 3
    gluteFocus.lifts[1].sets = 3
    gluteFocus.lifts[3].sets = 3
    let five = [
      Day(
        "Push",
        [
          Lift("Bench press", .chest), Lift("Incline dumbbell press", .chest),
          Lift("Overhead press", .shoulders), Lift("Cable triceps extension", .triceps),
        ]),
      Day(
        "Pull",
        [
          Lift("Neutral grip pulldown", .back), Lift("Chest supported row", .back),
          Lift("Prone dumbbell rear delt fly", .shoulders), Lift("Standing cable curl", .biceps),
        ]),
      Day(
        "Legs",
        [
          Lift("Back squat", .quads), Lift("Romanian deadlift", .hamstrings),
          Lift("Leg extension", .quads), Lift("Seated calf raise", .calves),
        ]),
      Day(
        "Upper",
        [
          Lift("Dumbbell bench press", .chest), Lift("Lat-focused cable row", .back),
          Lift("Standing cable lateral raise", .shoulders), Lift("Cable hammer curl", .biceps),
          Lift("Overhead cable triceps extension", .triceps),
        ]),
      Day(
        "Lower",
        [
          Lift("Quad-focused leg press", .quads), Lift("Barbell glute bridge", .glutes),
          Lift("Seated leg curl", .hamstrings), Lift("Straight leg calf raise", .calves),
          Lift("Cable crunch", .abs),
        ]),
    ]
    return [
      Program(name: "Arms and Delts", days: [arms, posterior, torso, quads]),
      Program(name: "Chest and Back", days: [upper, posterior, second, quads]),
      Program(name: "Quad Dominant", days: [legs, arms, hips, torso]),
      Program(name: "Glute-Ham Dominant", days: [gluteFocus, arms, quads, torso]),
      Program(name: "Push Pull Legs + Upper Lower", days: five),
    ]
  }
}

public struct WorkSet: Identifiable, Codable, Sendable {
  public var id = UUID()
  public var weight: Double
  public var reps: Int
  public var rpe: Double?
  public var logged = false
  public var volume: Double { logged ? weight * Double(reps) : 0 }
  public init(weight: Double, reps: Int, rpe: Double? = nil) {
    self.weight = weight
    self.reps = reps
    self.rpe = rpe
  }
}

public struct Exercise: Identifiable, Codable, Sendable {
  public var id = UUID()
  public var lift: Lift
  public var sets: [WorkSet]
  public var done = false
  public var note = ""
  public var previous = ""
  public var originalLift: Lift?
  public var logged: [WorkSet] { sets.filter(\.logged) }

  public init(_ lift: Lift, previous: [WorkSet] = []) {
    self.lift = lift
    self.previous = previous.map { "\($0.weight.formatted()) × \($0.reps)" }.joined(
      separator: " · ")
    let full =
      previous.count >= lift.sets && !lift.openEnded
      && previous.allSatisfy { $0.reps >= lift.high && $0.weight == previous.first?.weight }
    let hard = previous.contains { ($0.rpe ?? 0) > Double(lift.maxEffort) }
    let increase = full && !hard && (previous.first?.weight ?? 0) > 0
    sets = (0..<lift.sets).map { i in
      let last = previous.isEmpty ? nil : previous[min(i, previous.count - 1)]
      let weight = (last?.weight ?? 0) + (increase ? lift.increment : 0)
      let reps =
        increase
        ? lift.low : min(lift.high, max(lift.low, (last?.reps ?? lift.low - 1) + (hard ? 0 : 1)))
      return WorkSet(weight: weight, reps: lift.openEnded ? last?.reps ?? 1 : reps)
    }
  }
}

public struct Session: Identifiable, Codable, Sendable {
  public var id = UUID()
  public let program: String
  public let week: Int
  public let day: String
  public let start: Date
  public var exercises: [Exercise]
  public var restUntil: Date?
  public var restingExercise: UUID?
  public var readyAt: Date?
  public var end: Date?
  public var deadline: Date? {
    guard !exercises.isEmpty, exercises.allSatisfy(\.done) else { return nil }
    return readyAt?.addingTimeInterval(1800)
  }
  public var muscleSets: [Muscle: Int] {
    exercises.reduce(into: [:]) { counts, exercise in
      counts[exercise.lift.muscle, default: 0] += exercise.logged.count
    }
  }
  public var volume: Double { exercises.flatMap(\.sets).reduce(0) { $0 + $1.volume } }
  public init(_ plan: Program, prior: [String: [WorkSet]], start: Date = Date()) {
    self.program = plan.id
    self.week = plan.week
    self.day = plan.next.name
    self.start = start
    self.exercises = plan.next.lifts.map { Exercise($0, previous: prior[$0.id] ?? []) }
  }

  public mutating func mark(_ index: Int, done: Bool, at now: Date = Date()) {
    exercises[index].done = done
    if !exercises.allSatisfy(\.done) { readyAt = nil } else if readyAt == nil { readyAt = now }
  }

  public mutating func log(_ index: Int, set: Int, at now: Date = Date()) {
    let checked = !exercises[index].sets[set].logged
    exercises[index].sets[set].logged = checked
    if !checked { mark(index, done: false, at: now) }
    restingExercise = checked ? exercises[index].id : nil
    restUntil = checked ? now.addingTimeInterval(Double(exercises[index].lift.rest)) : nil
  }

  public mutating func substitute(_ index: Int, with lift: Lift, previous: [WorkSet]) {
    let current = exercises[index]
    guard current.logged.isEmpty else { return }
    var replacement = Exercise(lift, previous: previous)
    let original = current.originalLift ?? current.lift
    replacement.originalLift = lift.id == original.id ? nil : original
    replacement.note = current.note
    exercises[index] = replacement
    if restingExercise == current.id {
      restUntil = nil
      restingExercise = nil
    }
    mark(index, done: false)
  }

  public mutating func adjustRest(_ index: Int, seconds: Int, at now: Date = Date()) {
    let exercise = exercises[index]
    exercises[index].lift.rest = seconds
    if restingExercise == exercise.id, let end = restUntil, end > now {
      restUntil = max(now, end.addingTimeInterval(Double(seconds - exercise.lift.rest)))
    }
  }

  public mutating func addSet(_ index: Int) {
    let last = exercises[index].sets.last
    exercises[index].sets.append(WorkSet(weight: last?.weight ?? 0, reps: last?.reps ?? 1))
    mark(index, done: false)
  }

  public mutating func finish(at now: Date = Date(), manual: Bool = false) -> Bool {
    guard end == nil, manual || (deadline.map { now >= $0 } ?? false) else { return false }
    end = deadline == nil ? now : readyAt
    restUntil = nil
    restingExercise = nil
    return true
  }
}
