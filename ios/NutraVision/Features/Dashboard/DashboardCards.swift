import Charts
import NutraCore
import SwiftUI

/// The grey box every dashboard card sits in.
struct DashboardBox<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct VitalsCard: View {
    let bloodPressure: VitalLogRow?
    let glucose: VitalLogRow?
    let pregnant: Bool

    @AppStorage(GlucoseUnit.storageKey) private var glucoseUnit = GlucoseUnit.localDefault

    var body: some View {
        NavigationLink { VitalsView() } label: {
            DashboardBox {
                HStack {
                    Label("Vitals", systemImage: "heart.text.square").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.bad)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                HStack(alignment: .top, spacing: 12) {
                    tile("Blood pressure", bloodPressure.flatMap { v in
                        v.systolic.flatMap { s in v.diastolic.map { d in "\(s)/\(d)" } }
                    }, bloodPressure?.bloodPressureCategory(pregnant: pregnant).map { ($0.title, $0.color) })
                    tile("Blood sugar", glucose?.glucoseMgDl.map(glucoseUnit.format),
                         glucose?.glucoseCategory(pregnant: pregnant).map { ($0.title, $0.color) })
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows your readings and lets you log a new one")
    }

    private func tile(_ title: String, _ value: String?, _ category: (String, Color)?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Text(value ?? "Tap to log").font(value == nil ? Font.subheadline : Font.headline.monospacedDigit())
                .foregroundStyle(value == nil ? Color.secondary : Color.primary)
            if let category { CategoryChip(title: category.0, color: category.1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SymptomCard: View {
    let latest: SymptomLogRow?

    var body: some View {
        NavigationLink { SymptomsView() } label: {
            DashboardBox {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Symptoms", systemImage: "list.bullet.clipboard").font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent2)
                        if let latest {
                            Text(latest.symptoms.map(\.title).joined(separator: ", ")).font(.subheadline).lineLimit(2)
                            Text("Last logged \(latest.loggedAt.formatted(.relative(presentation: .named)))")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Text("How's your digestion today? Tap to log symptoms.").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let latest {
                        CategoryChip(title: "\(latest.severity)/10", color: SymptomDiary.severityColor(latest.severity))
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows your symptom diary and lets you log how you feel")
    }
}

struct StreakCard: View {
    let days: Int
    let loggedToday: Bool

    var body: some View {
        DashboardBox {
            HStack(spacing: 10) {
                Image(systemName: "book.closed.fill").font(.title3).foregroundStyle(Theme.accent2).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(days >= 2 ? "\(days) days in a row with food logged" : "Days in a row with food logged show here.")
                        .font(.subheadline.weight(.semibold))
                    if days >= 2 {
                        Text(loggedToday ? "Today is in there too." : "A day off is fine: the diary keeps everything.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Exercise logged today, and steps and active energy from Apple Health when it's connected.
struct ActivityCard: View {
    let exerciseKcal: Double?
    let steps: Int?
    let activeKcal: Double?

    var body: some View {
        DashboardBox {
            Label("Exercise", systemImage: "figure.walk").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent2)
            ReportLine(name: "Logged today", value: exerciseKcal.map(kcal) ?? "–")
            if HealthSync.shared.isConnected {
                ReportLine(name: "Steps", value: steps.map { $0.formatted() } ?? "–")
                ReportLine(name: "Active energy", value: activeKcal.map(kcal) ?? "–", detail: "From Apple Health, not added to your goal")
            }
        }
    }

    private func kcal(_ value: Double) -> String { TrendNutrient.calories.format(value) }
}

struct MealGoalsCard: View {
    let profile: ProfileRow
    let day: DayModel?

    var body: some View {
        NavigationLink { MealGoalsView() } label: {
            DashboardBox {
                HStack {
                    Label("Meal goals", systemImage: "chart.pie").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent2)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                if let split = profile.goalSettings.mealSplit {
                    MealGoalLines(day: day, profile: profile, split: split)
                } else {
                    Text("Split your calories and carbs over your meals.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Changes how the day is split")
    }
}

struct WeightCard: View {
    /// Oldest first.
    let weights: [WeightLogRow]
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault

    var body: some View {
        NavigationLink { WeightHistoryView() } label: {
            DashboardBox {
                HStack {
                    Text("Weight, last 30 days").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    if let last = weights.last {
                        Text(unit.format(kg: last.weightKg)).font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                if weights.count >= 2 { chart } else if weights.isEmpty {
                    Text("No weigh-ins yet.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows every weigh-in")
    }

    private var chart: some View {
        Chart(weights) { w in
            LineMark(x: .value("Date", w.measuredAt), y: .value(unit.rawValue, unit.value(fromKg: w.weightKg)))
                .foregroundStyle(Theme.accent)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        // Three date labels fit; four ran off the edge ("Nov…").
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 80)
        .accessibilityLabel("Weight over the last 30 days")
        .accessibilityValue(summary)
    }

    /// "From 84.1 kg to 82.0 kg", for VoiceOver.
    private var summary: String {
        guard let first = weights.first, let last = weights.last else { return "" }
        return "From \(unit.format(kg: first.weightKg)) to \(unit.format(kg: last.weightKg))"
    }
}
