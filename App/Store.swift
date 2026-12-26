import JournalKit
import Nutrition
import SwiftData
import SwiftUI
import Training
import UserNotifications

@Model final class Snapshot {
  var data: Data
  init(data: Data) { self.data = data }
}

@MainActor @Observable final class Store {
  // The container must outlive the context and its persisted Snapshot.
  private let container: ModelContainer
  private var context: ModelContext { container.mainContext }
  private let record: Snapshot
  private(set) var data: Journal
  var error: String?
  var tab = 2
  var revision = 0

  init(container: ModelContainer) throws {
    self.container = container
    let context = container.mainContext
    context.autosaveEnabled = false
    let rows = try context.fetch(FetchDescriptor<Snapshot>())
    if let existing = rows.first {
      record = existing
      data = try JSONDecoder().decode(Journal.self, from: existing.data)
      guard rows.count == 1, data.valid else { throw CocoaError(.fileReadCorruptFile) }
    } else {
      let initial = Journal()
      data = initial
      record = Snapshot(data: try JSONEncoder().encode(initial))
      context.insert(record)
      try context.save()
    }
    reconcile()
  }

  @discardableResult func update(_ change: (inout Journal) -> Void) -> Bool {
    var next = data
    change(&next)
    next.finish()
    let oldRest = data.active?.restUntil
    do {
      record.data = try JSONEncoder().encode(next)
      try context.save()
      data = next
      if oldRest != next.active?.restUntil { notifyRest(next.active?.restUntil) }
      return true
    } catch {
      context.rollback()
      self.error =
        "Could not save. Your previous entries are still available. \(error.localizedDescription)"
      return false
    }
  }

  func reconcile() {
    if let deadline = data.active?.deadline, deadline <= Date() { update { $0.finish() } }
  }

  func start() {
    guard data.active == nil else { return }
    update { $0.active = Session($0.program, prior: $0.previous) }
  }

  func edit(_ id: UUID, _ action: (inout Session) -> Void) {
    if data.active?.id == id {
      if let deadline = data.active?.deadline, deadline <= Date() {
        reconcile()
        return
      }
      update { journal in
        if var session = journal.active {
          action(&session)
          journal.active = session
        }
      }
    } else if let index = data.history.firstIndex(where: { $0.id == id }) {
      update { action(&$0.history[index]) }
    }
  }

  private func notifyRest(_ date: Date?) {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: ["rest"])
    guard let date, date > Date() else { return }
    let content = UNMutableNotificationContent()
    content.title = "Rest complete"
    content.sound = .default
    let trigger = UNTimeIntervalNotificationTrigger(
      timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
    center.add(UNNotificationRequest(identifier: "rest", content: content, trigger: trigger))
  }
}

@main struct LiftLogApp: App {
  @State private var store: Store?
  @State private var startupError: String?
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      if let store {
        Home(store: store).environment(store).id(store.revision)
          .onChange(of: phase) { _, phase in
            if phase == .active {
              store.reconcile()
              if store.data.health { store.importWeights() }
            }
          }
          .task(id: store.data.active?.deadline) {
            guard let deadline = store.data.active?.deadline else { return }
            try? await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
            if !Task.isCancelled { store.reconcile() }
          }
      } else if let startupError {
        ContentUnavailableView(
          "Unable to open journal", systemImage: "exclamationmark.triangle",
          description: Text(startupError))
      } else {
        ProgressView().task {
          do {
            let loaded = try Store(container: ModelContainer(for: Snapshot.self))
            store = loaded
            if loaded.data.health { loaded.importWeights() }
          } catch {
            startupError = error.localizedDescription
          }
        }
      }
    }
  }
}

struct Home: View {
  @Bindable var store: Store
  @State private var settings = false
  var body: some View {
    TabView(selection: $store.tab) {
      NavigationStack { ProgramsView() }.tabItem {
        Label("Programs", systemImage: "list.bullet.clipboard")
      }.tag(0)
      NavigationStack { MealsView() }.tabItem { Label("Meals", systemImage: "fork.knife") }.tag(1)
      NavigationStack {
        WorkoutView().toolbar {
          Button("Settings", systemImage: "gearshape") { settings = true }
        }
      }.tabItem { Label("Workout", systemImage: "dumbbell.fill") }.tag(2)
      NavigationStack { HistoryView() }.tabItem { Label("History", systemImage: "calendar") }.tag(3)
      NavigationStack { ProgressScreen() }.tabItem {
        Label("Progress", systemImage: "chart.xyaxis.line")
      }.tag(4)
    }
    .tint(Color("AccentColor"))
    .sheet(isPresented: $settings) { NavigationStack { SettingsView() } }
    .alert(
      "LiftLog",
      isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })
    ) {
      Button("OK") { store.error = nil }
    } message: {
      Text(store.error ?? "")
    }
  }
}

extension Date {
  var day: Date { Calendar.current.startOfDay(for: self) }
  func days(_ count: Int) -> Date { Calendar.current.date(byAdding: .day, value: count, to: self)! }
}

extension Double {
  var short: String { formatted(.number.precision(.fractionLength(0...2))) }
}
