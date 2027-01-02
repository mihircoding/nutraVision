import NutraCore
import SwiftUI

/// Meals, workouts, weigh-ins, vitals and symptoms in one list, newest day first. Older days load while scrolling.
struct HistoryView: View {
    let userId: UUID
    let subject: ProfileRow?

    @Environment(AppModel.self) private var app
    @State private var model = HistoryModel()
    @State private var filter: HistoryKind?
    /// What the list was loaded for, so coming back to the screen doesn't throw away the scroll position.
    @State private var loadedFor: String?

    private var profile: ProfileRow? { subject ?? app.profile }

    private var version: String {
        let own = subject == nil ? "\(app.logsVersion)|\(app.weightsVersion)|\(app.vitalsVersion)|\(app.symptomsVersion)" : ""
        return "\(filter?.rawValue ?? "all")|\(own)"
    }

    var body: some View {
        List {
            Section {
                Picker("Show", selection: $filter) {
                    Text("Everything").tag(HistoryKind?.none)
                    ForEach(HistoryKind.allCases) { Text($0.rawValue).tag(HistoryKind?.some($0)) }
                }
            }
            ForEach(model.days) { day in
                Section(day.day.formatted(.dateTime.weekday(.wide).month(.wide).day().year())) {
                    ForEach(day.items) { HistoryRow(item: $0, pregnant: profile?.isPregnant ?? false) }
                }
            }
            Section { footer }
        }
        .toolTitle("Timeline", subject: subject)
        .task(id: version) {
            guard loadedFor != version else { return }
            loadedFor = version
            model.restart()
            await model.loadOlder(userId: userId, kind: filter)
        }
        .refreshable {
            model.restart()
            await model.loadOlder(userId: userId, kind: filter)
        }
    }

    @ViewBuilder private var footer: some View {
        if let error = model.error {
            InlineError(message: error) { Task { await model.loadOlder(userId: userId, kind: filter) } }
        } else if model.reachedEnd {
            Text(model.days.isEmpty ? "Nothing logged yet" : "That's everything logged.")
                .font(.footnote).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 8) {
                ProgressView()
                Text("Loading…").foregroundStyle(.secondary)
            }
            // Again after each page, for as long as the end of the list stays on screen.
            .task(id: model.days.last?.day) {
                if loadedFor == version { await model.loadOlder(userId: userId, kind: filter) }  // else the list is about to restart
            }
        }
    }
}

private struct HistoryRow: View {
    let item: HistoryItem
    let pregnant: Bool

    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.localDefault
    @AppStorage(GlucoseUnit.storageKey) private var glucoseUnit = GlucoseUnit.localDefault

    var body: some View {
        switch item {
        case .meal(let meal, let foods):
            let kcal = foods.map(\.total).sum().kcal
            row("fork.knife", meal.title, foods.map(\.name).joined(separator: ", "), "\(whole(kcal)) kcal")
        case .workout(let workout):
            row(workout.kind.symbol, workout.kind.title, "\(whole(workout.durationMin)) min", "\(whole(workout.kcal)) kcal")
        case .weight(let weight):
            row("scalemass", "Weight", weight.source == .healthkit ? "From Apple Health" : nil, weightUnit.format(kg: weight.weightKg))
        case .vital(let vital):
            marked(vital.kind == .glucose ? "drop" : "heart") {
                VitalRowView(vital: vital, unit: glucoseUnit, pregnant: pregnant)
            }
        case .symptoms(let symptoms):
            marked("list.bullet.clipboard") { SymptomRowView(row: symptoms) }
        }
    }

    private func marked<Content: View>(_ icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.accent2).frame(width: 24).accessibilityHidden(true)
            content()
        }
    }

    private func row(_ icon: String, _ title: String, _ detail: String?, _ value: String) -> some View {
        marked(icon) {
            VStack(alignment: .leading, spacing: 2) {
                ReportLine(name: title, value: value, detail: detail)
                Text(item.date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
}
