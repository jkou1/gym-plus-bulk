import AVFoundation
import JournalKit
import Nutrition
import SwiftUI
import VisionKit

let mealNames = ["Breakfast", "Lunch", "Dinner", "Snacks"]
let nutrients = ["Calories", "Protein", "Carbs", "Fat"]

struct Macros: View {
  let total: Nutrients
  var target: Nutrients?
  var body: some View {
    VStack(spacing: 12) {
      ForEach(0..<4) { i in
        let value = total.values[i]
        let unit = i == 0 ? " kcal" : " g"
        VStack(spacing: 5) {
          HStack {
            Text(nutrients[i]).fontWeight(.medium)
            Spacer()
            Text(value.short + unit).monospacedDigit()
            if let goal = target?.values[i] {
              Text(" / " + goal.short).foregroundStyle(.secondary)
            }
          }
          if let goal = target?.values[i], goal > 0 {
            ProgressView(value: min(1, value / goal))
              .tint(value > goal ? .orange : .accentColor)
            Text(abs(goal - value).short + unit + (goal >= value ? " left" : " over"))
              .font(.caption).foregroundStyle(.secondary).frame(
                maxWidth: .infinity, alignment: .trailing)
          }
        }
      }
    }.padding(.vertical, 6)
  }
}

struct MealsView: View {
  @Environment(Store.self) private var store
  @State private var date = Date()
  @State private var meal = "Breakfast"
  @State private var query = ""
  @State private var scanning = false
  @State private var code: String?
  @State private var draft: Entry?
  @State private var manual = false
  @State private var manualFood: Food?
  @State private var saveMeal = false
  @State private var name = ""
  @State private var undo: [Entry] = []
  @State private var pending: String?
  var entries: [Entry] { store.data.entries.filter { $0.date.day == date.day } }
  var goal: Target? { store.data.targets.last(where: { $0.date.day <= date.day }) }
  var products: [Food] {
    let saved = store.data.favorites + store.data.entries.reversed().map(\.food)
    let candidates = query.isEmpty ? saved : saved + Catalog.foods
    let limit = query.isEmpty ? 12 : 80
    var ids = Set<String>()
    var matches: [Food] = []
    for food in candidates where query.isEmpty || food.name.localizedStandardContains(query) {
      guard ids.insert(food.id).inserted else { continue }
      matches.append(food)
      if matches.count == limit { break }
    }
    return matches
  }

  var body: some View {
    List {
      Section {
        DatePicker("Diary", selection: $date, in: ...Date(), displayedComponents: .date)
        Macros(total: entries.map(\.total).reduce(Nutrients(), +), target: goal?.values)
        NavigationLink(goal == nil ? "Set muscle gain targets" : "Weight and targets") {
          WeightView()
        }
      }
      Section {
        Picker("Meal", selection: $meal) {
          ForEach(mealNames, id: \.self) { Text($0) }
        }
        HStack {
          Button("Scan", systemImage: "barcode.viewfinder") { scan() }
          Spacer()
          Button("Manual", systemImage: "pencil") { manual = true }
        }.buttonStyle(.bordered).disabled(pending != nil)
        if pending != nil { ProgressView("Looking up product") }
        if let last = undo.first {
          Button(undo.count == 1 ? "Undo · \(last.food.name)" : "Undo · \(last.meal)") {
            let ids = Set(undo.map(\.id))
            if store.update({ $0.entries.removeAll { ids.contains($0.id) } }) {
              undo = []
            }
          }
        }
        TextField("Search foods, favorites and recent items", text: $query)
          .textFieldStyle(.roundedBorder)
        ForEach(products) { food in
          Button {
            choose(food)
          } label: {
            HStack {
              Text(food.name)
              Spacer()
              if store.data.favorites.contains(where: { $0.id == food.id }) {
                Image(systemName: "star.fill")
              }
            }
          }
        }
        if !query.isEmpty && products.isEmpty {
          Text("No results. Try a shorter name or enter a food manually.")
        }
      } header: {
        Text("Add food")
      } footer: {
        Text("USDA FoodData Central · Open Food Facts for packaged foods")
      }
      ForEach(mealNames, id: \.self) { group in
        let items = entries.filter { $0.meal == group }
        if !items.isEmpty {
          Section {
            let total = items.map(\.total).reduce(Nutrients(), +)
            Text("Protein \(total.protein.short) g · Carbs \(total.carbs.short) g · Fat \(total.fat.short) g")
              .font(.subheadline).foregroundStyle(.secondary)
            ForEach(items) { item in
              Button {
                draft = item
              } label: {
                HStack {
                  VStack(alignment: .leading) {
                    Text(item.food.name)
                    Text("\(item.quantity.short) \(item.food.unit)").font(.caption).foregroundStyle(
                      .secondary)
                  }
                  Spacer()
                  Text("\(item.total.calories.short) kcal")
                }
              }.swipeActions {
                Button("Delete", role: .destructive) {
                  if store.update({ $0.entries.removeAll { $0.id == item.id } }) {
                    undo.removeAll { $0.id == item.id }
                  }
                }
              }
            }
            Button("Save meal") {
              meal = group
              name = group
              saveMeal = true
            }
          } header: {
            Text("\(group) · \(items.map(\.total).reduce(Nutrients(), +).calories.short) kcal")
          }
        }
      }
      if !store.data.meals.isEmpty {
        Section("Saved meals") {
          ForEach(store.data.meals) { saved in
            NavigationLink(saved.name) {
              SavedMealReview(saved: saved, date: date, meal: meal) { entries in
                guard store.update({ $0.entries += entries }) else { return false }
                undo = entries
                return true
              }
            }.swipeActions {
              Button("Delete", role: .destructive) {
                store.update { $0.meals.removeAll { $0.id == saved.id } }
              }
            }
          }
        }
      }
    }
    .navigationTitle("Meals")
    .onChange(of: date) { _, _ in
      undo = []
      pending = nil
    }
    .sheet(isPresented: $scanning, onDismiss: lookup) {
      NavigationStack {
        Scanner { raw in
          code = raw
          scanning = false
        } unavailable: {
          scanning = false
          store.error = "The scanner could not start. Try search or manual entry."
        }
        .navigationTitle("Scan product").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cancel") { scanning = false } }
      }
    }
    .sheet(isPresented: $manual, onDismiss: {
      if let food = manualFood {
        manualFood = nil
        choose(food)
      }
    }) {
      ManualFood { food in
        manualFood = food
        manual = false
      }
    }
    .sheet(item: $draft) { entry in
      PortionView(entry: entry) { item in
        guard draft?.id == item.id else { return }
        let existing = store.data.entries.firstIndex { $0.id == item.id }
        if store.update({ journal in
          if let existing {
            journal.entries[existing] = item
          } else {
            journal.entries.append(item)
          }
        }) {
          if existing == nil { undo = [item] }
          draft = nil
          query = ""
        }
      }
    }
    .alert("Save meal", isPresented: $saveMeal) {
      TextField("Name", text: $name)
      Button("Save") {
        let saved = SavedMeal(name: name, entries: entries.filter { $0.meal == meal })
        if !name.isEmpty { store.update { $0.meals.append(saved) } }
      }
      Button("Cancel", role: .cancel) {}
    }
  }

  func choose(_ food: Food) {
    pending = nil
    draft = Entry(date: date, meal: meal, food: food, quantity: food.amount)
  }

  func scan() {
    Task {
      let granted = await AVCaptureDevice.requestAccess(for: .video)
      guard granted, DataScannerViewController.isSupported, DataScannerViewController.isAvailable
      else {
        store.error = "Camera unavailable. Check camera permissions or use search or manual entry."
        return
      }
      code = nil
      scanning = true
    }
  }

  func lookup() {
    guard let raw = code else { return }
    code = nil
    guard let id = Product.code(raw) else {
      store.error = "No product number found. Try the package barcode or search by name."
      return
    }
    if let food = (store.data.favorites + store.data.entries.reversed().map(\.food)).first(where: {
      $0.id == id
    }) {
      choose(food)
      return
    }
    pending = id
    Task {
      do {
        let food = try await Catalog.lookup(id)
        if pending == id { choose(food) }
      } catch {
        if pending == id {
          store.error =
            "Product unavailable or missing nutrition data. Search by name or enter the label manually."
        }
      }
      if pending == id { pending = nil }
    }
  }
}

struct SavedMealReview: View {
  @Environment(\.dismiss) private var dismiss
  let saved: SavedMeal
  let date: Date
  let meal: String
  let save: ([Entry]) -> Bool
  @State private var added = false

  var body: some View {
    List {
      ForEach(saved.entries) {
        Text("\($0.food.name) · \($0.quantity.short) \($0.food.unit)")
      }
      Macros(total: saved.entries.map(\.total).reduce(Nutrients(), +))
      Button("Add to \(meal)") {
        guard !added else { return }
        let entries = saved.entries.map {
          Entry(date: date, meal: meal, food: $0.food, quantity: $0.quantity)
        }
        added = save(entries)
        if added { dismiss() }
      }.disabled(added)
    }.navigationTitle(saved.name)
  }
}

struct ManualFood: View {
  @Environment(\.dismiss) private var dismiss
  let complete: (Food) -> Void
  @State private var name = ""
  @State private var values = Nutrients()
  var body: some View {
    NavigationStack {
      Form {
        TextField("Food name", text: $name)
        Section("Per serving") {
          LabeledContent("Calories") { TextField("kcal", value: $values.calories, format: .number) }
          LabeledContent("Protein (g)") { TextField("g", value: $values.protein, format: .number) }
          LabeledContent("Carbs (g)") { TextField("g", value: $values.carbs, format: .number) }
          LabeledContent("Fat (g)") { TextField("g", value: $values.fat, format: .number) }
        }.keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        Button("Review portion") { complete(Food(name: name, nutrients: values)) }
          .disabled(name.isEmpty || !values.valid)
      }.navigationTitle("Manual entry").toolbar { Button("Cancel") { dismiss() } }
    }
  }
}

struct PortionView: View {
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State var entry: Entry
  let confirm: (Entry) -> Void
  @State private var grams = false
  @State private var amountText = ""
  @FocusState private var editing: Bool
  var factor: Double { grams ? entry.food.grams ?? 1 : 1 }
  var amount: Double? {
    guard let value = try? Double(amountText, format: .number), value > 0, value.isFinite else {
      return nil
    }
    return value / factor
  }
  var saved: Bool { store.data.entries.contains(where: { $0.id == entry.id }) }
  var favorite: Bool { store.data.favorites.contains(where: { $0.id == entry.food.id }) }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(entry.food.name).font(.title2.bold())
          if entry.food.id.hasPrefix("USDA-") {
            Text("USDA FoodData Central").font(.caption).foregroundStyle(.secondary)
          } else if Product.code(entry.food.id) != nil {
            Text("Open Food Facts").font(.caption).foregroundStyle(.secondary)
          }
          Picker("Meal", selection: $entry.meal) { ForEach(mealNames, id: \.self) { Text($0) } }
          if let size = entry.food.grams {
            Text("One serving · \(size.short) g").foregroundStyle(.secondary)
            Toggle("Enter grams", isOn: $grams)
          }
          LabeledContent(grams ? "Grams" : "Quantity · \(entry.food.unit)") {
            TextField("Amount", text: $amountText)
              .keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($editing)
          }
          if let amount = entry.food.package, amount > 0 {
            Button("Whole package · \(amount.short) \(entry.food.unit)") {
              entry.quantity = amount
              amountText = (amount * factor).formatted(.number.precision(.fractionLength(0...6)))
            }
          }
        }
        Section("Nutrition preview") {
          if let amount, entry.food.portion(amount).valid {
            Macros(total: entry.food.portion(amount))
          } else {
            Text("Enter a valid quantity").foregroundStyle(.secondary)
          }
        }
        Button(saved ? "Save changes" : "Add to diary") {
          guard let amount else { return }
          entry.quantity = amount
          confirm(entry)
        }
        .disabled(amount.map { !entry.food.portion($0).valid } ?? true)
        .buttonStyle(.borderedProminent)
        Button(
          favorite ? "Remove favorite" : "Save favorite",
          systemImage: favorite ? "star.fill" : "star"
        ) {
          store.update { journal in
            if favorite {
              journal.favorites.removeAll { $0.id == entry.food.id }
            } else {
              journal.favorites.append(entry.food)
            }
          }
        }
      }
      .onAppear {
        amountText = (entry.quantity * factor).formatted(.number.precision(.fractionLength(0...6)))
      }
      .onChange(of: grams) { wasGrams, _ in
        let previousFactor = wasGrams ? entry.food.grams ?? 1 : 1
        if let value = try? Double(amountText, format: .number) {
          amountText = (value / previousFactor * factor).formatted(.number.precision(.fractionLength(0...6)))
        }
      }
      .navigationTitle("Confirm portion")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("Done") { editing = false }
        }
      }
    }
  }
}
