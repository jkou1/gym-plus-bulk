import Charts
import JournalKit
import Nutrition
import SwiftUI
import Training

struct HistoryView: View {
  @Environment(Store.self) private var store
  @State private var month = Date()
  @State private var date = Date()
  let cal = Calendar.current
  var beginning: Date { cal.dateInterval(of: .month, for: month)!.start }
  var offset: Int { (cal.component(.weekday, from: beginning) - cal.firstWeekday + 7) % 7 }
  var body: some View {
    List {
      Section {
        HStack {
          Button("Previous month", systemImage: "chevron.left") { move(-1) }.labelStyle(.iconOnly)
          Spacer()
          Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
          Spacer()
          Button("Next month", systemImage: "chevron.right") { move(1) }.labelStyle(.iconOnly)
        }.buttonStyle(.borderless)
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 4
        ) {
          ForEach(0..<7) { i in
            Text(cal.veryShortWeekdaySymbols[(i + cal.firstWeekday - 1) % 7])
              .foregroundStyle(.secondary).font(.caption)
          }
          ForEach(0..<offset, id: \.self) { _ in Color.clear }
          ForEach(0..<(cal.range(of: .day, in: .month, for: month)?.count ?? 0), id: \.self) { i in
            let day = beginning.days(i)
            let sessions = store.data.history.filter { $0.start.day == day }
            Button {
              date = day
            } label: {
              VStack(spacing: 3) {
                Text("\(i + 1)").font(.body.monospacedDigit())
                Circle().fill(sessions.isEmpty ? Color.clear : Color.accentColor).frame(
                  width: 5, height: 5)
              }.frame(maxWidth: .infinity, minHeight: 42)
                .background(
                  date.day == day ? Color.accentColor.opacity(0.18) : .clear,
                  in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
              .accessibilityLabel(
                "\(day.formatted(date: .long, time: .omitted)), \(sessions.count) workouts")
          }
        }
      }
      Section(date.formatted(date: .long, time: .omitted)) {
        let sessions = store.data.history.filter { $0.start.day == date.day }
        if sessions.isEmpty { Text("No completed workouts").foregroundStyle(.secondary) }
        ForEach(sessions) { session in
          NavigationLink {
            if let current = store.data.history.first(where: { $0.id == session.id }) {
              SessionView(session: current, live: false)
            }
          } label: {
            VStack(alignment: .leading) {
              Text(session.day + " · " + session.program).font(.headline)
              let length = max(
                0, Int((session.end ?? session.start).timeIntervalSince(session.start) / 60))
              Text("Week \(session.week) · \(length) min · \(session.volume.short) lb")
                .foregroundStyle(.secondary).font(.subheadline)
            }
          }
        }
      }
    }.navigationTitle("History")
  }
  func move(_ steps: Int) {
    month = cal.date(byAdding: .month, value: steps, to: beginning) ?? month
    date = beginning
  }
}

struct ProgressScreen: View {
  @Environment(Store.self) private var store
  @State private var monthly = false
  @State private var selected: Muscle?
  @State private var period = 7
  let cal = Calendar.current
  var totals: [(date: Date, volume: Double)] {
    let component: Calendar.Component = monthly ? .month : .weekOfYear
    let end = cal.dateInterval(of: component, for: Date())!.start
    return (0..<12).reversed().map { i in
      let start = cal.date(byAdding: component, value: -i, to: end)!
      let next = cal.date(byAdding: component, value: 1, to: start)!
      let volume = store.data.history.filter { $0.start >= start && $0.start < next }.map(\.volume)
        .reduce(0, +)
      return (start, volume)
    }
  }
  var counts: [Muscle: Int] {
    let start = Date().day.days(1 - period)
    return store.data.history.filter { $0.start >= start }.reduce(into: [:]) { counts, session in
      counts.merge(session.muscleSets, uniquingKeysWith: +)
    }
  }
  var body: some View {
    List {
      Section("Lifting volume · lb") {
        Picker("Interval", selection: $monthly) {
          Text("Weekly").tag(false)
          Text("Monthly").tag(true)
        }.pickerStyle(.segmented)
        let data = totals
        Text(data.last!.volume.short + " lb").font(.title.bold())
        Text(monthly ? "This month" : "This week").font(.caption).foregroundStyle(.secondary)
        if data.contains(where: { $0.volume > 0 }) {
          Chart(data, id: \.date) { point in
            BarMark(
              x: .value("Date", point.date, unit: monthly ? .month : .weekOfYear),
              y: .value("Volume", point.volume)
            )
            .foregroundStyle(Color.accentColor).cornerRadius(4)
          }.frame(height: 170)
          Text("Last 12 periods · weight × reps for logged sets")
            .font(.caption).foregroundStyle(.secondary)
        } else {
          Text("Finish a workout with logged weights and reps to see your lifting volume.")
            .font(.subheadline).foregroundStyle(.secondary)
        }
      }
      Section("Muscle activity") {
        Picker("Period", selection: $period) {
          Text("7 days").tag(7)
          Text("30 days").tag(30)
          Text("90 days").tag(90)
        }.pickerStyle(.segmented)
        let activity = counts
        HStack {
          MuscleMap(back: false, counts: activity, selection: $selected)
          MuscleMap(back: true, counts: activity, selection: $selected)
        }
        if let selected {
          LabeledContent(
            selected.rawValue.capitalized, value: "\(activity[selected, default: 0]) sets"
          )
          .font(.headline)
        }
        Text("Darker areas show more sets for the primary muscle. Tap an area for its count.")
          .font(.caption).foregroundStyle(.secondary)
        ForEach(Muscle.allCases) { muscle in
          LabeledContent(muscle.rawValue.capitalized, value: "\(activity[muscle, default: 0])")
        }
      }
      Section("Body weight · kg") {
        let weights = store.data.weights.sorted { $0.date < $1.date }
        if !weights.isEmpty {
          Chart(weights) { weight in
            LineMark(x: .value("Date", weight.date), y: .value("kg", weight.kg))
            PointMark(x: .value("Date", weight.date), y: .value("kg", weight.kg))
          }.chartYScale(domain: .automatic(includesZero: false)).frame(height: 160)
        }
        NavigationLink("Weight and nutrition targets") { WeightView() }
      }
    }.navigationTitle("Progress")
  }
}

struct MuscleMap: View {
  let back: Bool
  let counts: [Muscle: Int]
  @Binding var selection: Muscle?
  private var regions: [(Muscle, [CGPoint])] {
    let areas: [(Muscle, [(CGFloat, CGFloat)])] = [
      (.shoulders, [(15, 39), (30, 39), (39, 46), (42, 57), (37, 65), (29, 57), (25, 48)]),
      (back ? .triceps : .biceps, [(30, 59), (38, 67), (42, 81), (39, 89), (33, 81), (29, 69)]),
      (back ? .back : .chest, [(1, 40), (14, 39), (26, 50), (28, 62), (20, 71), (3, 71), (1, 65)]),
      (back ? .back : .abs, [(1, 74), (19, 74), (15, 88), (18, 108), (5, 118), (1, 111)]),
      (back ? .glutes : .abs, [(1, 113), (18, 110), (23, 125), (20, 139), (10, 143), (2, 135)]),
      (
        back ? .hamstrings : .quads,
        [(4, 142), (18, 145), (24, 137), (24, 161), (17, 187), (9, 191), (5, 177)]
      ),
      (.calves, [(8, 200), (18, 197), (22, 207), (17, 226), (12, 237), (9, 224), (6, 210)]),
    ]
    return areas.map { ($0.0, $0.1.map { CGPoint(x: $0.0, y: $0.1) }) }
  }

  var body: some View {
    VStack {
      GeometryReader { geometry in
        let scale = geometry.size.width / 124
        ZStack {
          Canvas { context, _ in
            context.translateBy(x: geometry.size.width / 2, y: 0)
            context.scaleBy(x: scale, y: scale)
            let base = Color(uiColor: .systemGray4)
            context.fill(
              Path(ellipseIn: CGRect(x: -12, y: 1, width: 24, height: 31)), with: .color(base))
            for direction in [-1.0, 1.0] {
              var side = context
              side.scaleBy(x: direction, y: 1)
              let outline = [
                (0, 25), (8, 25), (10, 34), (30, 37), (41, 45), (45, 65), (46, 84),
                (52, 99), (55, 117), (59, 125), (58, 138), (52, 142), (48, 128), (45, 116),
                (36, 94), (30, 84), (27, 69), (20, 92), (25, 128), (26, 155), (20, 188),
                (22, 211), (17, 241), (22, 250), (21, 256), (6, 256), (7, 229), (4, 208),
                (7, 190), (2, 166), (0, 140),
              ]
              var body = Path()
              body.move(to: CGPoint(x: 0, y: 25))
              for (x, y) in outline.dropFirst() { body.addLine(to: CGPoint(x: x, y: y)) }
              body.closeSubpath()
              side.fill(body, with: .color(base))
              for (muscle, points) in regions {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                let value = counts[muscle, default: 0]
                let color =
                  value == 0
                  ? Color(uiColor: .systemGray5)
                  : Color.accentColor.opacity(min(1, 0.18 + Double(value) / 16))
                side.fill(path, with: .color(color))
                if muscle == selection { side.stroke(path, with: .color(.primary), lineWidth: 1.2) }
              }
            }
          }
          .contentShape(Rectangle())
          .onTapGesture { position in
            let point = CGPoint(
              x: abs(position.x - geometry.size.width / 2) / scale, y: position.y / scale)
            selection =
              regions.first { region in
                var path = Path()
                path.addLines(region.1)
                path.closeSubpath()
                return path.contains(point)
              }?.0
          }
        }
      }.aspectRatio(124 / 258, contentMode: .fit)
      Text(back ? "Back" : "Front").font(.caption)
    }
  }
}
