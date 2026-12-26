import HealthKit
import JournalKit
import Nutrition
import SwiftUI

extension Store {
  func importWeights() {
    guard HKHealthStore.isHealthDataAvailable() else {
      error = "Apple Health is unavailable. Enter weight manually."
      return
    }
    Task {
      let health = HKHealthStore()
      let type = HKQuantityType(.bodyMass)
      do {
        try await health.requestAuthorization(toShare: [], read: [type])
        let predicate = HKQuery.predicateForSamples(withStart: Date().days(-90), end: Date())
        let query = HKSampleQueryDescriptor(
          predicates: [.quantitySample(type: type, predicate: predicate)],
          sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await query.result(for: health)
        guard data.health else { return }
        let weights = samples.map {
          Weight(
            id: $0.uuid, date: $0.startDate,
            kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)), imported: true)
        }
        update { journal in
          journal.weights.removeAll { $0.imported }
          var seen = Set(journal.weights.map(\.id))
          journal.weights += weights.filter {
            !journal.ignored.contains($0.id) && $0.kg > 0 && seen.insert($0.id).inserted
          }
        }
      } catch {
        self.error = "Unable to read weight. Check Health permissions or enter a weight manually."
      }
    }
  }
}

struct WeightView: View {
  @Environment(Store.self) private var store
  @State private var weight = 0.0
  @State private var date = Date()
  @State private var profile = Profile()
  @State private var proposed: Nutrients?
  @State private var adjustment = false
  var current: Target? { store.data.targets.last }
  var weights: [Weight] { store.data.weights.sorted { $0.date > $1.date } }
  var trend: Trend {
    Trend(weights: weights, entries: store.data.entries, target: current, today: Date())
  }
  var duplicates: [Weight] {
    weights.filter { imported in
      imported.imported
        && weights.contains {
          !$0.imported && $0.date.day == imported.date.day && abs($0.kg - imported.kg) < 0.15
        }
    }
  }

  func adjustmentStatus(_ trend: Trend) -> String {
    guard let current else { return "Set a daily target to start tracking your goal." }
    if !duplicates.isEmpty { return "Review possible duplicate weigh-ins before adjusting your target." }
    if trend.daysLogged < 10 || trend.weighInDays.contains(where: { $0 < 3 }) {
      return "Log meals on 10 of the last 14 days and weigh in on 3 days each week."
    }
    if current.date.day > Date().day.days(-14) {
      return "Review again after 14 full days on your current target."
    }
    if let intake = trend.intake, abs(intake - current.values.calories) > current.values.calories * 0.1 {
      return "Your logged intake differs from your target by more than 10%. Review your meal log first."
    }
    return "Keep your current targets."
  }

  var body: some View {
    Form {
      Section("Weight · kg") {
        Toggle(
          "Read weight from Apple Health",
          isOn: Binding(
            get: { store.data.health },
            set: { enabled in
              store.update {
                $0.health = enabled
                if !enabled { $0.weights.removeAll(where: \.imported) }
              }
              if enabled { store.importWeights() }
            }))
        if store.data.health {
          Button("Refresh last 90 days") { store.importWeights() }
        }
        DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
        TextField("Weight in kg", value: $weight, format: .number).keyboardType(.decimalPad)
        Button("Record weight") {
          store.update { $0.weights.append(Weight(date: date, kg: weight)) }
          profile.kg = weight
          weight = 0
        }.disabled(!(30...350).contains(weight))
        ForEach(duplicates) { item in
          Button(
            "Possible duplicate · \(item.kg.short) kg, \(item.date.formatted(date: .abbreviated, time: .omitted)) · Ignore Health entry"
          ) {
            store.update {
              $0.ignored.insert(item.id)
              $0.weights.removeAll { $0.id == item.id }
            }
          }
        }
      }
      Section("Weight trend") {
        let trend = self.trend
        if let average = trend.average { LabeledContent("7-day average", value: average.short + " kg") }
        if let change = trend.change {
          LabeledContent("Weekly change", value: change.short + " kg")
        }
        if let intake = trend.intake {
          LabeledContent("Average on logged days", value: intake.short + " kcal")
        }
        LabeledContent("Meal days · last 14", value: "\(trend.daysLogged)/14")
        LabeledContent("Weigh-in days · each week",
          value: trend.weighInDays.map(String.init).joined(separator: " / "))
        if let current {
          LabeledContent("Weekly goal", value: current.profile.weeklyKG.short + " kg")
        }
        if let values = trend.suggestion, let current, duplicates.isEmpty {
          Text(
            "Your weekly change differs from your goal of \(current.profile.weeklyKG.short) kg. Review a daily adjustment of \((values.calories - current.values.calories).short) kcal."
          )
          Button("Review adjustment") {
            profile = current.profile
            adjustment = true
            proposed = values
          }
        } else {
          Text(adjustmentStatus(trend)).font(.footnote).foregroundStyle(.secondary)
        }
      }
      if let current { Section("Current daily targets") { Macros(total: current.values) } }
      Section("Estimate daily targets") {
        LabeledContent("Age") { TextField("Years", value: $profile.age, format: .number) }
        LabeledContent("Height (cm)") { TextField("cm", value: $profile.cm, format: .number) }
        LabeledContent("Weight (kg)") { TextField("kg", value: $profile.kg, format: .number) }
        Picker("Equation", selection: $profile.male) {
          Text("Male").tag(true)
          Text("Female").tag(false)
        }
        Picker("Activity", selection: $profile.activity) {
          Text("Sedentary").tag(1.2)
          Text("Light").tag(1.375)
          Text("Moderate").tag(1.55)
          Text("High").tag(1.725)
        }
        LabeledContent("Goal (kg per week)") {
          TextField("kg", value: $profile.weeklyKG, format: .number)
        }
        Text(
          "Adult estimate using Mifflin–St Jeor, activity and a projected surplus. Enter age 18–100, height 100–250 cm, weight 30–350 kg and a gain goal of 0.01–0.5 kg per week."
        )
        .font(.footnote).foregroundStyle(.secondary)
        Button("Review estimate") {
          adjustment = false
          proposed = profile.estimate
        }
        .disabled(!profile.valid || !profile.estimate.valid)
      }.keyboardType(.decimalPad).multilineTextAlignment(.trailing)
      Section("Weigh-ins") {
        ForEach(weights) { item in
          LabeledContent(
            item.date.formatted(date: .abbreviated, time: .omitted),
            value: item.kg.short + " kg · " + (item.imported ? "Health" : "Manual")
          )
          .swipeActions {
            Button("Remove", role: .destructive) {
              store.update {
                if item.imported { $0.ignored.insert(item.id) }
                $0.weights.removeAll { $0.id == item.id }
              }
            }
          }
        }
      }
    }
    .navigationTitle("Weight and targets")
    .onAppear {
      if let current { profile = current.profile }
      if let latest = weights.first { profile.kg = latest.kg }
    }
    .sheet(isPresented: Binding(get: { proposed != nil }, set: { if !$0 { proposed = nil } })) {
      NavigationStack {
        Form {
          if let proposed {
            if adjustment, let current {
              Section("Current daily targets") { Macros(total: current.values) }
            }
            Section("Proposed daily targets") { Macros(total: proposed) }
            Button("Approve targets") {
              let target = Target(date: Date().day, profile: profile, values: proposed)
              if store.update({ $0.targets.append(target) }) { self.proposed = nil }
            }.buttonStyle(.borderedProminent)
          }
        }.navigationTitle(adjustment ? "Adjustment" : "Daily estimate")
          .toolbar { Button("Cancel") { proposed = nil } }
      }
    }
  }
}
