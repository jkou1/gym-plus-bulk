import Foundation
import Nutrition
import Training

public struct SavedMeal: Identifiable, Codable {
  public var id = UUID()
  public init(name: String, entries: [Entry]) {
    self.name = name
    self.entries = entries
  }
  public var name: String
  public var entries: [Entry]
}

public struct Journal: Codable {
  public init() {}
  public var version = 1
  public var programs = Program.library
  public var selected = 0
  public var active: Session?
  public var history: [Session] = []
  public var recent: [String: [WorkSet]] = [:]
  public var entries: [Entry] = []
  public var favorites: [Food] = []
  public var meals: [SavedMeal] = []
  public var weights: [Weight] = []
  public var targets: [Target] = []
  public var health = false
  public var ignored: Set<UUID> = []
  public var lastBackup: Date?

  public var program: Program { programs[selected] }
  public var previous: [String: [WorkSet]] {
    var result = recent
    for session in history {
      for exercise in session.exercises where !exercise.logged.isEmpty {
        result[exercise.lift.id] = exercise.logged
      }
    }
    return result
  }

  public mutating func finish(manual: Bool = false, now: Date = Date()) {
    guard var session = active, session.finish(at: now, manual: manual) else { return }
    history.append(session)
    if let index = programs.firstIndex(where: { $0.id == session.program }) {
      programs[index].advance()
    }
    active = nil
  }

  public var valid: Bool {
    guard version == 1, programs.indices.contains(selected),
      programs.map(\.id) == Program.library.map(\.id),
      programs.allSatisfy({ program in
        program.week > 0 && program.days.indices.contains(program.index)
          && ([program.days] + Array(program.overrides.values)).allSatisfy {
            $0.count == program.days.count
              && $0.allSatisfy {
                !$0.lifts.isEmpty
                  && $0.lifts.allSatisfy { $0.sets > 0 && $0.low > 0 && $0.high >= $0.low }
              }
          }
      })
    else { return false }
    let records = history + [active].compactMap { $0 }
    return Set(records.map(\.id)).count == records.count
      && Set(entries.map(\.id)).count == entries.count
      && records.allSatisfy {
        !$0.exercises.isEmpty && $0.exercises.allSatisfy { !$0.sets.isEmpty }
      } && history.allSatisfy { $0.end != nil } && active?.end == nil
      && entries.allSatisfy { $0.quantity > 0 && $0.food.amount > 0 && $0.total.valid }
  }
}
