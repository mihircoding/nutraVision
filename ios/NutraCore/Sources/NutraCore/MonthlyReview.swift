import Foundation

/// One finished month against as many days before it, in plain words, with a few ideas for what to do next.
public struct MonthlyReview: Equatable, Sendable {
    public struct Input: Sendable {
        public var month: DayWindow
        /// This and everything below cover the month and as many days before it.
        public var days: [LoggedDay]
        public var workouts: [WeeklyReport.Workout]
        public var weighIns: [WeighIn]
        public var bloodPressure: [(at: Date, systolic: Int, diastolic: Int)]
        public var glucose: [(at: Date, mgDl: Double)]
        public var symptoms: [Date]
        public var plan: IntakePlan
        public var addsExercise: Bool
        /// Today's: nil for an older month, whose ideas would be out of date.
        public var check: CalorieCheck?

        public init(month: DayWindow, days: [LoggedDay], workouts: [WeeklyReport.Workout], weighIns: [WeighIn],
                    bloodPressure: [(at: Date, systolic: Int, diastolic: Int)] = [], glucose: [(at: Date, mgDl: Double)] = [],
                    symptoms: [Date] = [], plan: IntakePlan, addsExercise: Bool, check: CalorieCheck?) {
            self.month = month
            self.days = days
            self.workouts = workouts
            self.weighIns = weighIns
            self.bloodPressure = bloodPressure
            self.glucose = glucose
            self.symptoms = symptoms
            self.plan = plan
            self.addsExercise = addsExercise
            self.check = check
        }
    }

    /// The screen a suggestion opens.
    public enum Place: String, Sendable { case visitSummary, recipes, vitals, calorieCheck, reminders }

    public struct Suggestion: Equatable, Sendable, Identifiable {
        public let place: Place
        public let text: String
        public var id: Place { place }
    }

    /// Fewer logged days than this say too little about a month.
    public static let enoughDays = 7
    public static let mostSuggestions = 3
    /// Conditions in which people are often asked to measure at home.
    private static let measured: Set<String> = ["hypertension", "t1_diabetes", "t2_diabetes", "heart_disease", "ckd", "pregnancy"]

    public let sections: [VisitSummary.Section]
    public let suggestions: [Suggestion]
    public let isEmpty: Bool

    /// The last calendar month that is over, or one before it.
    public static func month(_ back: Int = 1, before now: Date, calendar: Calendar = .current) -> DayWindow {
        let date = calendar.date(byAdding: .month, value: -back, to: now) ?? now
        guard let month = calendar.dateInterval(of: .month, for: date) else { return .last(30, before: now, calendar: calendar) }
        return DayWindow(start: month.start, end: month.end)
    }

    /// `formatGlucose` and `formatWeight` write mg/dL and kg values in the reader's units, unit included.
    public init(_ input: Input, now: Date, calendar: Calendar = .current, formatGlucose: (Double) -> String,
                formatWeight: (Double) -> String) {
        let month = input.month
        let before = month.previous(calendar: calendar)
        let report = WeeklyReport(week: month, days: input.days, workouts: input.workouts, weighIns: input.weighIns, plan: input.plan,
                                  addsExercise: input.addsExercise, now: now, calendar: calendar)
        let cautions = input.check?.analysis.cautions ?? []
        let readings = input.bloodPressure.map(\.at) + input.glucose.map(\.at)
        func count(_ dates: [Date], _ window: DayWindow) -> Int {
            Set(dates.filter(window.contains).map(calendar.startOfDay)).count
        }
        let symptomDays = count(input.symptoms, month)

        sections = [
            .init(title: "Food", lines: Self.food(report, input.plan, hidesCalories: !cautions.isEmpty)),
            .init(title: "Exercise", lines: [Self.exercise(report)]),
            .init(title: "Weight", lines: [Self.weight(report, showsChange: cautions.isEmpty, format: formatWeight)]),
            .init(title: "Readings", lines: Self.readings(input, month, before, format: formatGlucose)),
            .init(title: "Symptoms", lines: [Self.compare(symptomDays, count(input.symptoms, before), none: "None logged", "Logged on %")]),
        ]
        isEmpty = report.loggedDays == 0 && report.exercise.workouts == 0 && report.weightKg == nil && count(readings, month) == 0
            && symptomDays == 0
        suggestions = input.check == nil || isEmpty ? [] : Self.suggestions(
            report, input, cautions: cautions, readingDays: count(readings, month), symptomDays: symptomDays)
    }

    // MARK: What changed

    private static func food(_ report: WeeklyReport, _ plan: IntakePlan, hidesCalories: Bool) -> [String] {
        var out = [compare(report.loggedDays, report.previousLoggedDays, none: "None logged", "Logged on %")]
        // Comparing such a month would only cheer on eating less.
        if report.intakeIsLow { return out + [IntakePlan.lowIntakeNote(forDoctor: false)] }
        guard report.loggedDays >= enoughDays else {
            return report.loggedDays == 0 ? out : out + ["Averages need at least \(enoughDays) logged days."]
        }
        let compares = report.previousLoggedDays >= enoughDays
        var steady: [String] = []
        for row in report.rows where !(hidesCalories && row.nutrient == .calories) {
            let average = "\(row.nutrient.title): about \(row.nutrient.format(row.average)) a day"
            guard compares, let change = row.change, let previous = row.previous else {
                if row.nutrient == .calories || plan.aim(row.nutrient) == .limit { out.append(average) }
                continue
            }
            // A tenth is within what portions and days differ by anyway.
            if abs(change) < max(previous * 0.1, 1) {
                steady.append(row.nutrient.title.lowercased())
            } else {
                out.append("\(average), \(row.nutrient.format(abs(change))) \(change > 0 ? "more" : "less") than before")
            }
        }
        if !steady.isEmpty { out.append("About the same as before: \(steady.joined(separator: ", "))") }
        out += report.counts.filter { plan.aim($0.nutrient) == .limit }
            .map { "\($0.nutrient.title) within the limit on \($0.met) of \(days($0.of))" }
        return out
    }

    private static func exercise(_ report: WeeklyReport) -> String {
        func text(_ e: WeeklyReport.Exercise) -> String {
            e.workouts == 0 ? "none logged" : "\(e.workouts) workout\(e.workouts == 1 ? "" : "s"), \(whole(e.minutes)) minutes"
        }
        let now = text(report.exercise)
        return "\(now.prefix(1).uppercased())\(now.dropFirst()). Before: \(text(report.previousExercise))."
    }

    private static func weight(_ report: WeeklyReport, showsChange: Bool, format: (Double) -> String) -> String {
        guard let kg = report.weightKg else { return "No weigh-ins" }
        let average = "Average \(format(kg))"
        guard showsChange, let change = report.weightChangeKg else { return average }
        return abs(change) < 0.05 ? "\(average), the same as before" : "\(average), \(format(abs(change))) \(change > 0 ? "more" : "less") than before"
    }

    private static func readings(_ input: Input, _ month: DayWindow, _ before: DayWindow, format: (Double) -> String) -> [String] {
        func pressure(_ window: DayWindow) -> String? {
            ReadingSummary.bloodPressure(input.bloodPressure.filter { window.contains($0.at) }.map { ($0.systolic, $0.diastolic) })
        }
        func sugar(_ window: DayWindow) -> String? {
            ReadingSummary.glucose(mgDl: input.glucose.filter { window.contains($0.at) }.map(\.mgDl), format: format)
        }
        func lines(_ name: String, _ summary: (DayWindow) -> String?) -> [String] {
            guard let now = summary(month) else { return [] }
            return ["\(name): \(now)"] + (summary(before).map { ["Before: \($0)"] } ?? [])
        }
        let out = lines("Blood pressure", pressure) + lines("Blood sugar", sugar)
        return out.isEmpty ? ["None logged"] : out
    }

    private static func compare(_ now: Int, _ before: Int, none: String, _ some: String) -> String {
        (now == 0 ? none : some.replacingOccurrences(of: "%", with: days(now))) + ". Before: \(before == 0 ? "none" : days(before))."
    }

    private static func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
    private static func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }

    // MARK: Ideas

    /// The most important first.
    private static func suggestions(_ report: WeeklyReport, _ input: Input, cautions: [WeightPlanAnalysis.Caution], readingDays: Int,
                                    symptomDays: Int) -> [Suggestion] {
        var out: [Suggestion] = []
        func add(_ place: Place, _ text: String) {
            if out.count < mostSuggestions, !out.contains(where: { $0.place == place }) { out.append(Suggestion(place: place, text: text)) }
        }
        let careful = report.intakeIsLow || !cautions.isEmpty
        if careful { add(.visitSummary, "Talk with your doctor about your food and weight. The visit summary puts your last 30 days on one page to bring along.") }
        if report.loggedDays >= enoughDays, !report.intakeIsLow {
            let limits = report.counts.filter { input.plan.aim($0.nutrient) == .limit && $0.share < 0.5 }
            if let worst = limits.min(by: { $0.share < $1.share }) {
                add(.recipes, "\(worst.nutrient.title) was over your limit on most logged days. Recipes has dishes chosen for your conditions.")
            } else if let fiber = report.rows.first(where: { $0.nutrient == .fiber }), let target = input.plan.target(.fiber), fiber.average < target * 0.7 {
                add(.recipes, "Fiber was well under your target. Recipes with beans, whole grains or vegetables can help, unless your care team told you to limit fiber.")
            }
        }
        if readingDays == 0, !measured.isDisjoint(with: input.plan.conditions) {
            add(.vitals, "No blood pressure or blood sugar was logged. If your care team asked you to measure at home, you can keep the readings here.")
        }
        if symptomDays >= 3 {
            add(.visitSummary, "You logged symptoms on \(days(symptomDays)). The visit summary puts them on one page for your doctor.")
        }
        if let check = input.check, check.isOffered, report.loggedDays >= CalorieCheck.neededDays, report.weightKg != nil {
            add(.calorieCheck, "You logged enough to see whether your calorie target still fits you.")
        }
        if !careful, report.loggedDays * 2 < report.finishedDays {
            add(.reminders, "Food was logged on \(report.loggedDays) of \(days(report.finishedDays)). If you'd like a fuller picture, a reminder at mealtimes can help.")
        }
        return out
    }
}

extension MonthlyReview {
    /// To share, by the person themselves.
    public func text(title: String, period: String, note: String) -> String {
        var parts = ["\(title)\n\(period)"]
        parts += sections.map { ([$0.title] + $0.lines.map { "- \($0)" }).joined(separator: "\n") }
        parts.append(note)
        return parts.joined(separator: "\n\n")
    }
}
