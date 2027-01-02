import NutraCore
import SwiftUI

/// What to do about a reading. Worked out on the iPhone, so it's there without a connection.
enum VitalAdvice {
    static func bloodPressure(_ category: BloodPressureCategory, pregnant: Bool) -> String? {
        switch category {
        case .crisis where pregnant:
            return "In pregnancy this is an emergency, even if you feel well. Call your doctor or midwife now, or go to the hospital. Measure again in 5 minutes, but don't wait for it to call. If you have a severe headache, vision changes, pain in your upper belly, trouble breathing, chest pain or a seizure, call 911."
        case .stage2 where pregnant:
            return "In pregnancy, call your doctor or midwife today about 140/90 or higher. If you have a severe headache, vision changes, pain in your upper belly, trouble breathing or chest pain, call 911 or go to the hospital now."
        case .crisis:
            return "Wait 5 minutes and measure again. If it's still over 180/120, contact your doctor now. If you also have chest pain, shortness of breath, back pain, numbness, weakness, trouble speaking or vision changes, call 911."
        case .low:
            return "Under 90/60 is normal for some people. If you feel dizzy or lightheaded, sit or lie down, and tell your doctor. For fainting, confusion, chest pain, trouble breathing or cold, clammy skin, call 911."
        case .normal, .elevated, .stage1, .stage2:
            return nil
        }
    }

    static func glucose(_ category: GlucoseCategory, pregnant: Bool, unit: GlucoseUnit) -> String? {
        switch category {
        case .low:
            return "Follow your care plan. For most people that's 15 g of fast-acting carbs, such as half a cup of juice, then check again in 15 minutes."
        case .veryLow:
            return "Treat it now: 15 g of fast-acting carbs, then check again in 15 minutes. If you can't safely eat or drink, someone should give glucagon or call 911."
        case .veryHigh:
            return "Follow your care plan. Check for ketones if you've been told to, and contact your doctor if it stays this high. If you're vomiting, confused, very drowsy, breathing fast, or your breath smells fruity, call 911 or go to the emergency room."
        case .inRange, .high:
            return pregnant ? "Usual goals in pregnancy: under \(unit.format(95)) before meals, \(unit.format(140)) one hour after and \(unit.format(120)) two hours after. Follow the ones your care team gave you." : nil
        }
    }
}

extension VitalLogRow {
    /// Came from a cuff or meter just now, and is dangerous. `self` must be the newest reading of its kind.
    func needsAdvice(pregnant: Bool, now: Date = Date()) -> Bool {
        guard source == .healthkit, let reading else { return false }
        return ReadingFreshness.needsAdvice(reading, context: glucoseContext, at: measuredAt, pregnant: pregnant, now: now)
    }
}

/// The advice for a dangerous reading that arrived from Apple Health, without the form that would have given it. Shows
/// nothing for old readings.
struct FreshReadingAdvice: View {
    /// The newest of each kind.
    let bloodPressure: VitalLogRow?
    let glucose: VitalLogRow?
    let pregnant: Bool

    @AppStorage(GlucoseUnit.storageKey) private var unit = GlucoseUnit.localDefault

    private var readings: [VitalLogRow] { [bloodPressure, glucose].compactMap { $0 }.filter { $0.needsAdvice(pregnant: pregnant) } }

    var body: some View {
        ForEach(readings) { reading in
            VStack(alignment: .leading, spacing: 8) {
                Label(title(reading), systemImage: "exclamationmark.octagon.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.bad)
                if let text = advice(reading) { Text(text).font(.subheadline) }
                ForEach(reading.kind == .glucose ? AdviceSources.glucose : AdviceSources.bloodPressure, id: \.self) { SourceLink(source: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.bad.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func title(_ reading: VitalLogRow) -> String {
        let value = reading.bloodPressureText ?? reading.glucoseMgDl.map(unit.format) ?? ""
        let today = Calendar.current.isDateInToday(reading.measuredAt)
        let time = reading.measuredAt.formatted(date: .omitted, time: .shortened)
        return "\(reading.kind.title) \(value), \(today ? "today" : "yesterday") at \(time)"
    }

    private func advice(_ reading: VitalLogRow) -> String? {
        if let category = reading.bloodPressureCategory(pregnant: pregnant) {
            return VitalAdvice.bloodPressure(category, pregnant: pregnant)
        }
        return reading.glucoseCategory(pregnant: pregnant).flatMap { VitalAdvice.glucose($0, pregnant: pregnant, unit: unit) }
    }
}

/// Goes under the advice in a form: nobody may count on a doctor having seen it.
struct NotSentYetNote: View {
    var body: some View {
        if !DiarySync.shared.isConnected {
            Label("There's no connection, so your care team won't see this until your iPhone syncs. If you need help, call.",
                  systemImage: "wifi.slash")
                .font(.footnote)
        }
    }
}

/// On the person's own list: which entries their care team can't see yet.
struct UnsentNote: View {
    let table: SyncTable

    private var count: Int { DiarySync.shared.changes.filter { $0.table == table }.count }

    var body: some View {
        if count > 0 {
            Section {
                Label("\(count == 1 ? "1 change hasn't" : "\(count) changes haven't") synced yet, so your care team can't see \(count == 1 ? "it" : "them").",
                      systemImage: "arrow.triangle.2.circlepath")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// For doctors: a gap isn't proof that nothing was measured. The server can't know what is still on a patient's iPhone.
struct MayNotHaveSyncedNote: View {
    static let text = "Entries made without a connection appear once the patient's iPhone syncs, so something recent may be missing."

    var body: some View {
        Text(Self.text).font(.footnote).foregroundStyle(.secondary)
    }
}
