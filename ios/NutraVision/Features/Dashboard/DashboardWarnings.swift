import NutraCore
import SwiftUI

/// What must be seen whichever cards someone hid. Shown above everything they can arrange.
struct DashboardWarnings: View {
    let profile: ProfileRow
    let day: DayModel?
    let weighIns: [WeighIn]
    /// Reasons against a goal that changes by weekday, once everything they depend on has loaded.
    let cautions: [WeightPlanAnalysis.Caution]
    let bloodPressure: VitalLogRow?
    let glucose: VitalLogRow?
    let shown: [DashboardCard]

    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.localDefault
    @AppStorage(GlucoseUnit.storageKey) private var glucoseUnit = GlucoseUnit.localDefault

    var body: some View {
        // A smart scale's reading arrives without the form that would warn about it.
        if let gain = RapidWeightGain.find(in: weighIns, conditions: profile.conditions, now: Date()) {
            VStack(alignment: .leading, spacing: 8) {
                Label(gain.advice { weightUnit.format(kg: $0) }, systemImage: "exclamationmark.octagon.fill")
                    .font(.subheadline).foregroundStyle(Theme.bad)
                ForEach(AdviceSources.weightGain, id: \.self) { SourceLink(source: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.bad.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        // From a cuff or meter, so there was no form to say what to do.
        FreshReadingAdvice(bloodPressure: bloodPressure, glucose: glucose, pregnant: profile.isPregnant)
        if !shown.contains(.vitals) {
            ForEach(readings, id: \.self) { text in
                NavigationLink { VitalsView() } label: { warning(text) }.buttonStyle(.plain)
            }
        }
        if !shown.contains(.nutrients) {
            ForEach(overLimits, id: \.self) { warning($0) }
        }
        if profile.dayGoals.varies, !cautions.isEmpty {
            NavigationLink { WeekdayGoalsView() } label: {
                CareNote(text: "Your calorie goal is lower on some weekdays. The same goal every day is the safer choice right now. Tap to see why.")
            }
            .buttonStyle(.plain)
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline).foregroundStyle(Theme.bad)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.bad.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    /// Today's readings that call for another one.
    private var readings: [String] {
        var out: [String] = []
        if let v = bloodPressure, isToday(v), !v.needsAdvice(pregnant: profile.isPregnant), let s = v.systolic, let d = v.diastolic,
           v.bloodPressureCategory(pregnant: profile.isPregnant)?.recheckMinutes != nil {
            out.append("Your last blood pressure was very high: \(s)/\(d). Tap to check again.")
        }
        if let v = glucose, isToday(v), !v.needsAdvice(pregnant: profile.isPregnant), let mg = v.glucoseMgDl, v.glucoseCategory(pregnant: profile.isPregnant)?.recheckMinutes != nil {
            out.append("Your last blood sugar was low: \(glucoseUnit.format(mg)). Tap to check again.")
        }
        return out
    }

    private func isToday(_ reading: VitalLogRow) -> Bool { Calendar.current.isDateInToday(reading.measuredAt) }

    private var overLimits: [String] {
        guard let day, day.loaded else { return [] }
        let plan = profile.intakePlan
        let eaten = day.consumed
        return plan.nutrients.filter { $0 != .protein && plan.aim($0) == .limit }.compactMap { nutrient in
            guard let limit = plan.target(nutrient), let value = nutrient.value(in: eaten), value > limit else { return nil }
            return "Over today's \(nutrient.title.lowercased()) limit: \(nutrient.format(value)) of \(nutrient.format(limit))."
        }
    }
}
