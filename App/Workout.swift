import JournalKit
import SwiftUI
import Training
import UserNotifications

struct ProgramsView: View {
  @Environment(Store.self) private var store
  var body: some View {
    List {
      Section {
        ForEach(0..<4) { i in program(i) }
      } header: {
        Text("Alberto Núñez · Upper Lower")
      } footer: {
        Text(
          "Arms and Delts uses the published first week. Other variations and later weeks use editable estimates. Check your plan and adjust each week before training."
        )
      }
      Section("Five days · Original program") { program(4) }
    }
    .navigationTitle("Programs")
  }

  func program(_ i: Int) -> some View {
    let plan = store.data.programs[i]
    return NavigationLink {
      ProgramDetail(index: i)
    } label: {
      HStack {
        VStack(alignment: .leading) {
          Text(plan.name).font(.headline)
          Text("Week \(plan.week) · \(plan.next.name)").foregroundStyle(.secondary).font(
            .subheadline)
        }
        Spacer()
        if store.data.selected == i {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
        }
      }
    }
  }
}

struct ProgramDetail: View {
  @Environment(Store.self) private var store
  let index: Int
  var plan: Program { store.data.programs[index] }
  var body: some View {
    Form {
      Section("Next workout") {
        Stepper(
          "Week \(plan.week)",
          value: Binding(
            get: { plan.week },
            set: { value in
              store.update { $0.programs[index].week = value }
            }), in: 1...520)
        Picker(
          "Day",
          selection: Binding(
            get: { plan.index },
            set: { value in
              store.update { $0.programs[index].index = value }
            })
        ) {
          ForEach(plan.days.indices, id: \.self) { i in Text(plan.days[i].name).tag(i) }
        }
        Button("Select program") {
          store.update { $0.selected = index }
          store.tab = 2
        }.buttonStyle(.borderedProminent)
      }.disabled(store.data.active != nil)
      if store.data.active != nil { Text("Finish your current workout to switch programs.") }
      Section("Week \(plan.week) · Edit prescriptions") {
        ForEach(plan.activeDays.indices, id: \.self) { i in
          NavigationLink {
            DayEditor(program: index, week: plan.week, index: i, day: plan.activeDays[i])
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text(plan.activeDays[i].name)
              Text("\(plan.activeDays[i].lifts.count) exercises · \(plan.activeDays[i].lifts.map(\.sets).reduce(0,+)) sets")
                .font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }.disabled(store.data.active != nil)
      Section("Recent lifts") {
        ForEach(
          plan.activeDays.flatMap(\.lifts).reduce(into: [Lift]()) { result, lift in
            if !result.contains(where: { $0.id == lift.id }) { result.append(lift) }
          }
        ) { lift in
          NavigationLink(lift.name) { RecentLift(lift: lift) }
        }
      }
    }.navigationTitle(plan.name)
  }
}

struct DayEditor: View {
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  let program: Int
  let week: Int
  let index: Int
  @State var day: Day
  @State private var allWeeks = false
  var body: some View {
    Form {
      Section {
        ForEach($day.lifts) { $lift in
          NavigationLink {
            LiftFields(lift: $lift)
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text(lift.name)
              Text(lift.prescription).font(.caption).foregroundStyle(.secondary)
            }
          }
        }.onDelete { day.lifts.remove(atOffsets: $0) }
          .onMove { day.lifts.move(fromOffsets: $0, toOffset: $1) }
        Button("Add exercise") { day.lifts.append(Lift("New exercise", .back)) }
        NavigationLink("Paste exercise list") { PasteDay(day: $day) }
      }
      Toggle("Use as default for other weeks", isOn: $allWeeks)
      Button("Save day") {
        if store.update({ journal in
          journal.programs[program].save(day, at: index, week: week, asDefault: allWeeks)
        }) {
          dismiss()
        }
      }.disabled(
        day.lifts.isEmpty || Set(day.lifts.map(\.id)).count != day.lifts.count
          || day.lifts.contains { $0.name.trimmingCharacters(in: .whitespaces).isEmpty })
    }.navigationTitle(day.name).toolbar { EditButton() }
  }
}

extension Lift {
  var repLabel: String {
    if openEnded { return "\(low)+" }
    return low == high ? "\(low)" : "\(low)–\(high)"
  }

  var effortLabel: String {
    effort == maxEffort ? "\(effort)" : "\(effort)–\(maxEffort)"
  }

  var prescription: String { "\(sets) × \(repLabel) · RPE \(effortLabel)" }
}

struct PasteDay: View {
  @Environment(\.dismiss) private var dismiss
  @Binding var day: Day
  @State private var input = ""
  @State private var preview: [Lift] = []
  @State private var problem: String?

  var body: some View {
    Form {
      Section {
        TextEditor(text: $input).frame(minHeight: 150).autocorrectionDisabled()
          .onChange(of: input) { _, _ in
            preview = []
            problem = nil
          }
        Button("Preview exercises") {
          do {
            preview = try Day.parseLifts(input)
            problem = nil
          } catch {
            preview = []
            problem = error.localizedDescription
          }
        }.disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if let problem { Text(problem).foregroundStyle(.red) }
      } header: {
        Text("One exercise per line")
      } footer: {
        Text("Name, muscle, sets, reps, RPE. Example\nBench press, chest, 3, 8-10, 7-9\nCable curl, biceps, 2, 10-15, 10")
      }
      Section("Muscles") {
        Text(Muscle.allCases.map(\.rawValue).joined(separator: ", ")).font(.footnote)
      }
      if !preview.isEmpty {
        Section("Review") {
          ForEach(preview) { lift in
            LabeledContent(lift.name, value: lift.prescription)
          }
          Button("Use this list") {
            day.lifts = preview
            dismiss()
          }
          Text("Review the day and tap Save day to apply it.").font(.footnote)
        }
      }
    }.navigationTitle("Paste exercises")
  }
}

struct LiftFields: View {
  @Binding var lift: Lift
  var body: some View {
    Form {
      TextField("Exercise", text: $lift.name)
      Picker("Primary muscle", selection: $lift.muscle) {
        ForEach(Muscle.allCases) { Text($0.rawValue.capitalized).tag($0) }
      }
      Stepper("Sets · \(lift.sets)", value: $lift.sets, in: 1...20)
      Stepper("Minimum reps · \(lift.low)", value: $lift.low, in: 1...lift.high)
      Stepper("Maximum reps · \(lift.high)", value: $lift.high, in: lift.low...100)
      Toggle("Open-ended reps", isOn: $lift.openEnded)
      Stepper("Minimum RPE · \(lift.effort)", value: $lift.effort, in: 1...lift.maxEffort)
      Stepper("Maximum RPE · \(lift.maxEffort)", value: $lift.maxEffort, in: lift.effort...10)
      Stepper("Rest · \(lift.rest) s", value: $lift.rest, in: 15...600, step: 15)
      Stepper(
        "Increase · \(lift.increment.short) lb", value: $lift.increment, in: 0.5...50, step: 0.5)
    }.navigationTitle("Prescription")
  }
}

struct RecentLift: View {
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  let lift: Lift
  @State private var sets: [WorkSet] = []
  var body: some View {
    Form {
      Section("Previous session · lb and reps") {
        ForEach($sets) { $set in
          HStack {
            TextField("lb", value: $set.weight, format: .number).keyboardType(.decimalPad)
            TextField("Reps", value: $set.reps, format: .number).keyboardType(.numberPad)
            TextField("RPE", value: $set.rpe, format: .number).keyboardType(.decimalPad)
          }
        }.onDelete { sets.remove(atOffsets: $0) }
        Button("Add set") { sets.append(WorkSet(weight: 0, reps: lift.low)) }
      }
      Button("Save reference") {
        if store.update({ $0.recent[lift.id] = sets }) { dismiss() }
      }.disabled(
        sets.contains {
          $0.weight < 0 || $0.reps < 1 || ($0.rpe.map { !(1...10).contains($0) } ?? false)
        })
    }.navigationTitle(lift.name).onAppear {
      sets = store.data.recent[lift.id] ?? Exercise(lift).sets
    }
  }
}

struct WorkoutView: View {
  @Environment(Store.self) private var store
  var body: some View {
    if let session = store.data.active {
      SessionView(session: session, live: true).id(session.id)
    } else {
      let plan = store.data.program
      List {
        Section {
          VStack(alignment: .leading, spacing: 10) {
            Text(plan.name).font(.subheadline).foregroundStyle(.secondary)
            Text(plan.next.name).font(.largeTitle.bold())
            Text("Week \(plan.week) · Day \(plan.index + 1) of \(plan.days.count)")
            Button {
              store.start()
              Task {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [
                  .alert, .sound,
                ])
              }
            } label: {
              Label("Start workout", systemImage: "play.fill").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large)
          }.padding(.vertical, 8)
        }
        if store.data.selected < 4 && (store.data.selected != 0 || plan.week > 1) {
          Section {
            Label("Editable estimate", systemImage: "info.circle")
            Text("Compare this week with your Boostcamp plan before starting.").font(.subheadline)
          }
        }
        Section("Today’s exercises") {
          ForEach(plan.next.lifts) { lift in
            HStack {
              Text(lift.name)
              Spacer()
              Text(lift.prescription)
                .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
          }
        }
        NavigationLink("Edit plan or enter recent lifts") {
          ProgramDetail(index: store.data.selected)
        }
      }.navigationTitle("Workout")
    }
  }
}

struct SessionView: View {
  @Environment(Store.self) private var store
  let session: Session
  let live: Bool
  @State private var expanded: UUID?
  @State private var didOpen = false
  @State private var finishing = false
  @State private var swapping: Int?
  @FocusState private var focused: Bool

  var body: some View {
    ScrollView {
      LazyVStack(spacing: 10) {
        ForEach(Array(session.exercises.enumerated()), id: \.element.id) { i, exercise in
          VStack(spacing: 10) {
            Button {
              expanded = expanded == exercise.id ? nil : exercise.id
            } label: {
              HStack {
                Image(systemName: exercise.done ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(exercise.done ? Color.accentColor : .secondary)
                Text(exercise.lift.name).font(.headline).multilineTextAlignment(.leading)
                Spacer()
                Text("\(exercise.logged.count)/\(exercise.sets.count)").font(
                  .subheadline.monospacedDigit())
                Image(systemName: expanded == exercise.id ? "chevron.down" : "chevron.right")
              }.frame(minHeight: 44)
            }.buttonStyle(.plain)
            if expanded == exercise.id { detail(i, exercise) }
          }.padding(14).background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 18))
        }
        if live {
          Button("Finish Workout") { finishing = true }.buttonStyle(.borderedProminent).controlSize(
            .large
          )
          .padding(.vertical)
        }
      }.padding()
    }
    .safeAreaInset(edge: .top, spacing: 0) {
      if live {
        timer.padding(.horizontal, 18).padding(.vertical, 10)
          .background(.regularMaterial)
      }
    }
    .background(Color(uiColor: .systemGroupedBackground))
    .navigationTitle("Week \(session.week) · \(session.day)").navigationBarTitleDisplayMode(.inline)
    .onAppear {
      if !didOpen {
        didOpen = true
        expanded = session.exercises.first(where: { !$0.done })?.id ?? session.exercises.first?.id
      }
    }
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button("Done") { focused = false }
      }
    }
    .confirmationDialog("Finish this workout?", isPresented: $finishing, titleVisibility: .visible)
    {
      Button("Finish now") { store.update { $0.finish(manual: true) } }
    } message: {
      Text("Only logged sets count. This advances your program to the next day.")
    }
    .sheet(isPresented: Binding(get: { swapping != nil }, set: { if !$0 { swapping = nil } })) {
      if let index = swapping {
        SwapView { lift in
          store.edit(session.id) {
            $0.substitute(index, with: lift, previous: store.data.previous[lift.id] ?? [])
            expanded = $0.exercises[index].id
          }
        }
      }
    }
  }

  var timer: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("\(session.exercises.filter(\.done).count) of \(session.exercises.count) done")
          Spacer()
          if let end = session.restUntil {
            let remaining = max(0, Int(ceil(end.timeIntervalSince(context.date))))
            Label(
              remaining == 0
                ? "Rest complete" : String(format: "%d:%02d", remaining / 60, remaining % 60),
              systemImage: "timer"
            ).font(.headline.monospacedDigit()).foregroundStyle(.tint)
            Button("Clear", systemImage: "xmark.circle") {
              store.edit(session.id) {
                $0.restUntil = nil
                $0.restingExercise = nil
              }
            }
            .labelStyle(.iconOnly)
          }
        }
        if let deadline = session.deadline {
          Text("Finishes automatically at \(deadline.formatted(date: .omitted, time: .shortened))")
            .foregroundStyle(.tint)
        }
      }.font(.subheadline)
    }
  }

  func detail(_ i: Int, _ e: Exercise) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      if let original = e.originalLift {
        Text("In place of \(original.name)").font(.caption).foregroundStyle(.secondary)
      }
      if !live {
        Text(e.logged.isEmpty ? "No logged sets" : "\(e.logged.count) logged · \(e.logged.map(\.volume).reduce(0, +).short) lb")
          .font(.subheadline).foregroundStyle(.secondary)
      }
      if !e.previous.isEmpty {
        Text("Last · \(e.previous)").font(.caption).foregroundStyle(.secondary)
      }
      Text(
        "Target \(e.lift.repLabel) reps · RPE \(e.lift.effortLabel)"
      )
      .font(.subheadline)
      if live || !e.logged.isEmpty {
        HStack {
          Text("Set").frame(width: 24)
          ForEach(["lb", "Reps", "RPE"], id: \.self) { Text($0).frame(maxWidth: .infinity) }
          Text("Log").frame(width: 44)
        }.font(.caption).foregroundStyle(.secondary)
      }
      ForEach(e.sets.indices.filter { live || e.sets[$0].logged }, id: \.self) { j in
        let set = e.sets[j]
        HStack {
          Text("\(j + 1)").frame(width: 24)
          TextField("lb", value: field(i, j, \.weight), format: .number).keyboardType(.decimalPad)
          TextField("Reps", value: field(i, j, \.reps), format: .number).keyboardType(.numberPad)
          TextField("–", value: field(i, j, \.rpe), format: .number).keyboardType(.decimalPad)
            .accessibilityLabel("Optional effort for set \(j+1)")
          Button {
            focused = false
            store.edit(session.id) { $0.log(i, set: j) }
          } label: {
            Image(systemName: set.logged ? "checkmark.circle.fill" : "circle")
              .font(.title2).frame(width: 44, height: 44)
          }.accessibilityLabel("Log set \(j + 1)").disabled(!live)
        }.focused($focused).multilineTextAlignment(.center).textFieldStyle(.roundedBorder)
          .font(.body.monospacedDigit())
          .background(
            set.logged ? Color.accentColor.opacity(0.12) : .clear,
            in: RoundedRectangle(cornerRadius: 10))
      }
      if live {
        if !e.logged.isEmpty {
          Text("To swap, first uncheck the logged sets.").font(.caption).foregroundStyle(.secondary)
        }
        HStack {
          Button("Add set", systemImage: "plus") { store.edit(session.id) { $0.addSet(i) } }
          Spacer()
          Menu("Options") {
            Button("Swap exercise") { swapping = i }.disabled(!e.logged.isEmpty)
            if let original = e.originalLift {
              Button("Return to \(original.name)") {
                store.edit(session.id) { session in
                  session.substitute(i, with: original, previous: store.data.previous[original.id] ?? [])
                  expanded = session.exercises[i].id
                }
              }.disabled(!e.logged.isEmpty)
            }
            Button("Remove last set") {
              store.edit(session.id) { $0.exercises[i].sets.removeLast() }
            }.disabled(e.sets.count <= 1 || e.sets.last?.logged == true)
          }
        }.font(.subheadline)
        Stepper(
          "Rest · \(e.lift.rest) s",
          value: Binding(
            get: { e.lift.rest },
            set: { value in
              store.edit(session.id) { $0.adjustRest(i, seconds: value) }
            }), in: 15...600, step: 15)
      }
      TextField(
        "Notes",
        text: Binding(
          get: { e.note },
          set: { value in
            store.edit(session.id) { $0.exercises[i].note = value }
          }), axis: .vertical
      ).focused($focused).textFieldStyle(.roundedBorder)
      if live {
        Button {
          focused = false
          store.edit(session.id) { $0.mark(i, done: !e.done) }
        } label: {
          Text(e.done ? "✓ Done · Reopen" : "Mark exercise Done").frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent).controlSize(.large)
      }
    }
  }

  func field<T>(_ i: Int, _ j: Int, _ key: WritableKeyPath<WorkSet, T>) -> Binding<T> {
    Binding(
      get: { session.exercises[i].sets[j][keyPath: key] },
      set: { value in
        if key == \WorkSet.weight, let weight = value as? Double, !(0...5000).contains(weight) { return }
        if let reps = value as? Int, !(1...999).contains(reps) { return }
        if key == \WorkSet.rpe, let rpe = value as? Double, !(1...10).contains(rpe) { return }
        store.edit(session.id) { current in
          guard current.exercises.indices.contains(i), current.exercises[i].sets.indices.contains(j),
            current.exercises[i].sets[j].id == session.exercises[i].sets[j].id else { return }
          current.exercises[i].sets[j][keyPath: key] = value
        }
      })
  }
}

struct SwapView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(Store.self) private var store
  let select: (Lift) -> Void
  @State private var query = ""
  @State private var custom = Lift("", .chest)
  var body: some View {
    NavigationStack {
      List {
        Section("Custom") {
          TextField("Exercise name", text: $custom.name)
          Picker("Muscle", selection: $custom.muscle) {
            ForEach(Muscle.allCases) { Text($0.rawValue.capitalized).tag($0) }
          }
          Button("Use custom exercise") {
            var lift = custom
            lift.name = custom.name.trimmingCharacters(in: .whitespacesAndNewlines)
            select(lift)
            dismiss()
          }.disabled(custom.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        Section("Exercises") {
          let lifts = store.data.programs.flatMap { $0.activeDays.flatMap(\.lifts) }
          ForEach(
            lifts.reduce(into: [Lift]()) { result, lift in
              if !result.contains(where: { $0.id == lift.id })
                && (query.isEmpty || lift.name.localizedStandardContains(query))
              {
                result.append(lift)
              }
            }
          ) { lift in
            Button(lift.name) {
              select(lift)
              dismiss()
            }
          }
        }
      }.searchable(text: $query).navigationTitle("Swap exercise")
    }
  }
}
