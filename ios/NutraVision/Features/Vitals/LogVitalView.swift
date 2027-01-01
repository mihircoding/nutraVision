import NutraCore
import SwiftUI

/// Log one blood pressure or blood sugar reading. Readings in a dangerous range say what to do next.
struct LogVitalView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GlucoseUnit.storageKey) private var unit = GlucoseUnit.localDefault
    @State private var kind: VitalKind
    @State private var date = Date()
    @State private var systolic = ""
    @State private var diastolic = ""
    @State private var pulse = ""
    @State private var glucose = ""
    @State private var context = GlucoseContext.fasting
    @State private var note = ""
    @State private var saving = false
    @State private var error: String?
    /// When the reminder to measure again comes, once asked for.
    @State private var recheckAt: Date?
    @State private var remindersOff = false

    init(kind: VitalKind) {
        _kind = State(initialValue: kind)
    }

    private func int(_ text: String, in range: ClosedRange<Int>) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces)).flatMap { range.contains($0) ? $0 : nil }
    }

    private var sys: Int? { int(systolic, in: 50...300) }
    private var dia: Int? { int(diastolic, in: 30...200) }
    private var pulseValue: Int? { int(pulse, in: 20...250) }
    private var pulseOK: Bool { pulse.trimmingCharacters(in: .whitespaces).isEmpty || pulseValue != nil }

    /// The bottom number is never the higher one: 130/80 typed as 80/130 would read as a crisis.
    private var looksSwapped: Bool {
        guard kind == .bloodPressure, let sys, let dia else { return false }
        return sys <= dia
    }

    private var typedGlucose: Double? { Double(glucose.replacingOccurrences(of: ",", with: ".")) }

    private var mgDl: Double? {
        guard let v = typedGlucose, v > 0 else { return nil }
        let mg = unit.mgDl(fromEntered: v)
        return (10...1000).contains(mg) ? mg : nil
    }

    /// The unit the meter more likely shows. In the wrong one a low reading gets the advice for a very high one.
    private var likelyUnit: GlucoseUnit? {
        guard kind == .glucose, let typedGlucose,
              GlucoseUnitCheck.looksLikeOtherUnit(typedGlucose, isMmol: unit == .mmolL) else { return nil }
        return unit == .mgDl ? .mmolL : .mgDl
    }

    /// For someone whose reading really is that extreme.
    private var ifUnitIsRight: String {
        unit == .mgDl
            ? "If it really is \(unit.rawValue), this is dangerously low: treat it now with 15 g of fast-acting carbs, and get help if you can't safely eat or drink."
            : "If it really is \(unit.rawValue), this is dangerously high: contact your doctor now, or call 911 if you're vomiting, confused, very drowsy or breathing fast."
    }

    private var pregnant: Bool { app.profile?.isPregnant ?? false }

    private var canSave: Bool {
        switch kind {
        case .bloodPressure: return sys != nil && dia != nil && !looksSwapped && pulseOK
        case .glucose: return mgDl != nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Reading", selection: $kind) {
                    Text("Blood pressure").tag(VitalKind.bloodPressure)
                    Text("Blood sugar").tag(VitalKind.glucose)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                Section {
                    DatePicker("Time", selection: $date, in: ...Date())
                    switch kind {
                    case .bloodPressure:
                        number("Systolic (top)", "120", $systolic, "mmHg", label: "Systolic in millimeters of mercury")
                        number("Diastolic (bottom)", "80", $diastolic, "mmHg", label: "Diastolic in millimeters of mercury")
                        number("Pulse", "optional", $pulse, "bpm", label: "Pulse in beats per minute")
                    case .glucose:
                        HStack {
                            Text("Blood sugar")
                            Spacer()
                            TextField(unit == .mgDl ? "110" : "6.1", text: $glucose)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                                .accessibilityLabel("Blood sugar in \(unit.rawValue)")
                            Picker("Unit", selection: $unit) {
                                ForEach(GlucoseUnit.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.menu).labelsHidden()
                        }
                        Picker("When", selection: $context) {
                            ForEach(GlucoseContext.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                    }
                }

                if looksSwapped {
                    Section {
                        Text("The top number should be higher than the bottom one. Check that they aren't swapped.")
                            .font(.subheadline).foregroundStyle(Theme.bad)
                    }
                } else if let likelyUnit {
                    Section {
                        Text("That's extremely \(unit == .mgDl ? "low" : "high") for \(unit.rawValue). Does your meter show \(likelyUnit.rawValue)?")
                            .font(.subheadline)
                        Button("Change to \(likelyUnit.rawValue)") { unit = likelyUnit }
                        if mgDl != nil { Text(ifUnitIsRight).font(.footnote) }
                        recheckReminder
                    }
                } else if let advice {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            CategoryChip(title: advice.title, color: advice.color)
                            if let text = advice.text { Text(text).font(.subheadline) }
                        }
                        .accessibilityElement(children: .combine)
                        recheckReminder
                    }
                }

                Section("Note") {
                    TextField("Optional, e.g. after a walk", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                }

                Section("Sources") {
                    ForEach(kind == .glucose ? AdviceSources.glucose : AdviceSources.bloodPressure, id: \.self) { SourceLink(source: $0) }
                }

                if let error {
                    Section { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
                }
            }
            .onChange(of: kind) { recheckAt = nil }
            .navigationTitle("Log \(kind.title.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving || !canSave) }
            }
        }
    }

    private func number(_ title: String, _ placeholder: String, _ text: Binding<String>, _ unit: String,
                        label: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 80)
                .accessibilityLabel(label)
            Text(unit).foregroundStyle(.secondary).lineLimit(1).fixedSize().frame(minWidth: 44, alignment: .leading)
        }
    }

    /// Only for a reading just taken: the advice is to treat it, then measure again.
    private var recheckMinutes: Int? {
        guard date.timeIntervalSinceNow > -30 * 60 else { return nil }
        switch kind {
        case .bloodPressure:
            guard let sys, let dia, !looksSwapped else { return nil }
            return BloodPressureCategory.classify(systolic: sys, diastolic: dia, pregnant: pregnant).recheckMinutes
        case .glucose:
            return mgDl.flatMap { GlucoseCategory.classify(mgDl: $0, context: context).recheckMinutes }
        }
    }

    /// Works before saving, and without a connection.
    @ViewBuilder private var recheckReminder: some View {
        if let minutes = recheckMinutes {
            if let recheckAt, recheckAt > Date() {
                Label("Reminder set for \(recheckAt.formatted(date: .omitted, time: .shortened))", systemImage: "bell.fill")
                    .font(.subheadline)
            } else {
                Button("Remind me in \(minutes) minutes", systemImage: "bell") {
                    let reading = kind
                    Task {
                        if await DailyReminder.scheduleRecheck(reading, minutes: minutes) {
                            recheckAt = Date().addingTimeInterval(Double(minutes) * 60)
                        } else {
                            remindersOff = true
                        }
                    }
                }
                if remindersOff {
                    Text("Notifications are off for NutraVision, so set a timer instead.").font(.footnote).foregroundStyle(Theme.bad)
                }
            }
        }
    }

    /// The category of what's typed so far, and for dangerous readings what to do.
    private var advice: (title: String, color: Color, text: String?)? {
        switch kind {
        case .bloodPressure:
            guard let sys, let dia else { return nil }
            let c = BloodPressureCategory.classify(systolic: sys, diastolic: dia, pregnant: pregnant)
            let text: String?
            switch c {
            case .crisis where pregnant:
                text = "In pregnancy this is an emergency, even if you feel well. Call your doctor or midwife now, or go to the hospital. Measure again in 5 minutes, but don't wait for it to call. If you have a severe headache, vision changes, pain in your upper belly, trouble breathing, chest pain or a seizure, call 911."
            case .stage2 where pregnant:
                text = "In pregnancy, call your doctor or midwife today about 140/90 or higher. If you have a severe headache, vision changes, pain in your upper belly, trouble breathing or chest pain, call 911 or go to the hospital now."
            case .crisis:
                text = "Wait 5 minutes and measure again. If it's still over 180/120, contact your doctor now. If you also have chest pain, shortness of breath, back pain, numbness, weakness, trouble speaking or vision changes, call 911."
            case .low:
                text = "Under 90/60 is normal for some people. If you feel dizzy or lightheaded, sit or lie down, and tell your doctor. For fainting, confusion, chest pain, trouble breathing or cold, clammy skin, call 911."
            case .normal, .elevated, .stage1, .stage2:
                text = nil
            }
            return (c.title, c.color, text)
        case .glucose:
            guard let mgDl else { return nil }
            let c = GlucoseCategory.classify(mgDl: mgDl, context: context, pregnant: pregnant)
            let text: String?
            switch c {
            case .low:
                text = "Follow your care plan. For most people that's 15 g of fast-acting carbs, such as half a cup of juice, then check again in 15 minutes."
            case .veryLow:
                text = "Treat it now: 15 g of fast-acting carbs, then check again in 15 minutes. If you can't safely eat or drink, someone should give glucagon or call 911."
            case .veryHigh:
                text = "Follow your care plan. Check for ketones if you've been told to, and contact your doctor if it stays this high. If you're vomiting, confused, very drowsy, breathing fast, or your breath smells fruity, call 911 or go to the emergency room."
            case .inRange, .high:
                text = pregnant ? "Usual goals in pregnancy: under \(unit.format(95)) before meals, \(unit.format(140)) one hour after and \(unit.format(120)) two hours after. Follow the ones your care team gave you." : nil
            }
            return (c.title, c.color, text)
        }
    }

    private func save() {
        guard let userId = Backend.shared.userId, canSave else { return }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var row = VitalLogRow(userId: userId, measuredAt: date, kind: kind)
        row.note = trimmedNote.isEmpty ? nil : String(trimmedNote.prefix(500))
        switch kind {
        case .bloodPressure:
            row.systolic = sys
            row.diastolic = dia
            row.pulse = pulseValue
        case .glucose:
            row.glucoseMgDl = mgDl.map { ($0 * 10).rounded() / 10 }
            row.glucoseContext = context
        }
        saving = true
        error = nil
        let needsRecheck = recheckMinutes != nil
        Task {
            defer { saving = false }
            do {
                try await Backend.shared.insertVital(row)
                if !needsRecheck { await DailyReminder.cancelRecheck(row.kind, measuredAt: row.measuredAt) }
                app.vitalsVersion += 1
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
