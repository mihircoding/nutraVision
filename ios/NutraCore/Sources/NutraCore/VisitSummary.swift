import Foundation

/// The last weeks on one page, for an appointment with a clinic that may not use the app.
public enum VisitSummary {
  public struct Section: Equatable, Sendable, Identifiable {
    public let title: String
    public let lines: [String]
    public var id: String { title }
  }

  public struct Input {
    public var days: Int
    public var bloodPressure: [(systolic: Int, diastolic: Int)] = []
    public var glucose: [(mgDl: Double, context: GlucoseContext)] = []
    /// Oldest first.
    public var weights: [WeighIn] = []
    public var conditions: [String] = []
    public var symptoms: [SymptomEntry] = []
    /// One total per day with any food or drink logged. Leave today out: it isn't over.
    public var foodDays: [Nutrients] = []
    /// The calorie goal of each of `foodDays`, when weekdays or exercise make them differ.
    public var foodGoals: [Double]?
    public var fluidDays: [Double] = []
    public var targets: Targets
    public var fluidLimitMl: Double?
    public var mineralLimits = MineralLimits.none

    public init(days: Int, targets: Targets) {
      self.days = days
      self.targets = targets
    }
  }

  /// `formatGlucose` and `formatWeight` write mg/dL and kg values in the reader's units, unit included.
  public static func sections(_ input: Input, formatGlucose: (Double) -> String, formatWeight: (Double) -> String) -> [Section] {
    var out: [Section] = []
    var flags = VitalFlags.flags(bloodPressure: input.bloodPressure, glucose: input.glucose,
                                 fluidDays: input.fluidDays, fluidLimitMl: input.fluidLimitMl,
                                 pregnant: input.conditions.contains("pregnancy"))
      + SymptomFlags.flags(entries: input.symptoms, days: input.days)
      + PatientFlags.flags(days: input.foodDays, targets: input.targets, dailyGoalKcal: input.targets.kcal,
                           goals: input.foodGoals, mineralLimits: input.mineralLimits)
    if let gain = RapidWeightGain.find(in: input.weights, conditions: input.conditions, now: Date()) {
      flags.insert(gain.flag(format: formatWeight), at: 0)
    }
    if let loss = RapidWeightLoss.find(in: input.weights, now: Date()) { flags.append(loss.flag(format: formatWeight)) }
    if !flags.isEmpty {
      out.append(Section(title: "To discuss", lines: (flags.filter(\.isUrgent) + flags.filter { !$0.isUrgent }).map(\.text)))
    }

    var pressure = [ReadingSummary.bloodPressure(input.bloodPressure) ?? none]
    if input.bloodPressure.count > 1 {
      pressure.append("Systolic \(range(input.bloodPressure.map(\.systolic))), diastolic \(range(input.bloodPressure.map(\.diastolic))) mmHg")
    }
    out.append(Section(title: "Blood pressure", lines: pressure))

    let sugars = input.glucose.map(\.mgDl)
    var sugar = [ReadingSummary.glucose(mgDl: sugars, format: formatGlucose) ?? none]
    if let low = sugars.min(), let high = sugars.max(), sugars.count > 1 {
      sugar.append("Lowest \(formatGlucose(low)), highest \(formatGlucose(high))")
    }
    sugar += ReadingSummary.glucoseByTime(input.glucose, format: formatGlucose)
    out.append(Section(title: "Blood sugar", lines: sugar))

    var weight = none
    if let first = input.weights.first, let last = input.weights.last {
      weight = "Latest \(formatWeight(last.kg))"
      if input.weights.count > 1 {
        let change = last.kg - first.kg
        weight += abs(change) < 0.05 ? ", unchanged since the first weigh-in"
          : ", \(change > 0 ? "up" : "down") \(formatWeight(abs(change))) since the first weigh-in"
      }
    }
    out.append(Section(title: "Weight", lines: [weight]))

    out.append(Section(title: "Symptoms", lines: symptomLines(input.symptoms)))
    out.append(Section(title: "Food", lines: foodLines(input)))
    if !input.fluidDays.isEmpty || input.fluidLimitMl != nil {
      var line = none
      if !input.fluidDays.isEmpty {
        line = "Average \(whole(mean(input.fluidDays))) ml a day over \(days(input.fluidDays.count))"
      }
      if let limit = input.fluidLimitMl { line += "; daily limit \(whole(limit)) ml" }
      out.append(Section(title: "Drinks logged", lines: [line]))
    }
    return out
  }

  private static let none = "Nothing logged"

  private static func symptomLines(_ entries: [SymptomEntry]) -> [String] {
    guard !entries.isEmpty else { return [none] }
    var counts: [Symptom: Int] = [:]
    for entry in entries { for symptom in Set(entry.symptoms) { counts[symptom, default: 0] += 1 } }
    // Ties in the order the app lists them, so the page reads the same every time.
    let order = Symptom.allCases.filter { counts[$0] != nil }.enumerated()
      .sorted { (-counts[$0.element, default: 0], $0.offset) < (-counts[$1.element, default: 0], $1.offset) }.map(\.element)
    let worst = entries.map(\.severity).max() ?? 0
    return order.map { "\($0.title): \(counts[$0, default: 0]) time\(counts[$0] == 1 ? "" : "s")" } + ["Worst severity \(worst) of 10"]
  }

  private static func foodLines(_ input: Input) -> [String] {
    guard !input.foodDays.isEmpty else { return [none] }
    func line(_ name: String, _ value: (Nutrients) -> Double, _ target: Double, _ unit: String, _ word: String) -> String {
      "\(name): \(whole(mean(input.foodDays.map(value)))) \(unit) (\(word) \(whole(target)))"
    }
    let t = input.targets
    return ["Average of \(days(input.foodDays.count)) with food logged"]
      + [line("Calories", { $0.kcal }, input.foodGoals.map(mean) ?? t.kcal, "kcal", input.foodGoals == nil ? "goal" : "average goal"), line("Protein", { $0.proteinG }, t.proteinG, "g", "target"),
         line("Carbs", { $0.carbsG }, t.carbsG, "g", "target"), line("Sodium", { $0.sodiumMg }, t.sodiumMg, "mg", "limit"),
         line("Saturated fat", { $0.satFatG }, t.satFatG, "g", "limit"), line("Fiber", { $0.fiberG }, t.fiberG, "g", "target")]
      + Mineral.allCases.compactMap { mineral in
        guard let limit = input.mineralLimits[mineral] else { return nil }
        let known = input.foodDays.compactMap { $0[keyPath: mineral.path] }
        // At least: foods that don't list it aren't in here.
        return known.isEmpty ? "\(mineral.title): not listed for these foods (limit \(whole(limit)) mg)"
          : "\(mineral.title): at least \(whole(mean(known))) mg (limit \(whole(limit)))"
      }
  }

  private static func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(max(values.count, 1)) }
  private static func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
  private static func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
  private static func range(_ values: [Int]) -> String { "\(values.min() ?? 0) to \(values.max() ?? 0)" }
}

/// Whether a food's amount is a weight or a volume. Both are stored as one number, since labels give nutrients per 100 of either.
public enum AmountUnit {
  /// "ml" for a serving like "1 can (355 ml)"; "g" otherwise, also when both are given ("30 g with 125 ml milk").
  public static func of(servingDesc: String) -> String {
    let text = servingDesc.lowercased()
    func has(_ unit: String) -> Bool { text.range(of: "[0-9] ?\(unit)\\b", options: .regularExpression) != nil }
    return has("ml") && !has("g") ? "ml" : "g"
  }
}
