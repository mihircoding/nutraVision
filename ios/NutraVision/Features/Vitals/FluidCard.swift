import NutraCore
import SwiftUI

/// Today's drinks with one-tap amounts, against the patient's fluid limit when they have one
/// (common with kidney disease, heart failure and cirrhosis), or else the goal they set.
struct FluidCard: View {
    /// False on the water screen itself.
    var showsLink = true
    var onChange: () -> Void = {}

    @Environment(AppModel.self) private var app
    @AppStorage(VolumeUnit.storageKey) private var unit = VolumeUnit.ml
    private var settings: WaterSettingsModel { .shared }
    @State private var drinks: [FluidLogRow] = []
    @State private var busy = false
    /// False until today's drinks arrive: a total that misses the earlier ones could hide going over a limit.
    @State private var loaded = false
    /// The day `drinks` belong to.
    @State private var shownDay: DateInterval?
    @State private var error: String?
    /// Room for "+500 ml", more with larger text.
    @ScaledMetric(relativeTo: .subheadline) private var sizeWidth = 84.0
    /// A drink that couldn't be saved. Retry sends the same row, so it's stored once even if only the reply was lost.
    @State private var unsaved: FluidLogRow?

    private var total: Double { drinks.reduce(0) { $0 + $1.ml } }
    private var limit: Double? { app.profile?.fluidLimitMl }
    private var goal: Double? {
        if case .goal(let goal) = settings.aim(for: app.profile) { return goal }
        return nil
    }
    private var over: Bool { limit.map { total > $0 } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsLink {
                NavigationLink { WaterView() } label: { header }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the week, your goal and drink sizes")
            } else {
                header
            }
            if let limit {
                ProgressView(value: min(total, limit), total: limit)
                    .tint(over ? Theme.bad : .blue)
                    .accessibilityHidden(true)
            } else if let goal {
                ProgressView(value: min(total, goal), total: goal).tint(.blue).accessibilityHidden(true)
            }
            HStack(alignment: .top, spacing: 8) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: unit == .ml ? sizeWidth : sizeWidth * 1.3), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                    ForEach(settings.sizes, id: \.self) { ml in
                        Button("+\(unit.format(ml: Double(ml)))") { Task { await add(Double(ml)) } }
                            .buttonStyle(.bordered).controlSize(.small).tint(.blue)
                            .lineLimit(1).fixedSize()
                            .accessibilityLabel("Add \(unit.spoken(ml: Double(ml)))")
                    }
                }
                if let last = drinks.last {
                    Button { Task { await undo(last) } } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Undo last drink, \(unit.spoken(ml: last.ml))")
                }
            }
            .disabled(busy || unsaved != nil)
            if over, let limit {
                Text("Over your daily limit of \(unit.format(ml: limit)).").font(.caption).foregroundStyle(Theme.bad)
            }
            if let unsaved {
                InlineError(message: "\(unit.format(ml: unsaved.ml)) isn't saved yet. \(error ?? "")") { Task { await save(unsaved) } }
                Button("Discard it") {
                    self.unsaved = nil
                    error = nil
                    Backend.shared.forgetUnsavedFluid()
                    Task { await load() }  // it may have been stored, with only the reply lost
                }
                .font(.footnote).disabled(busy)
            } else if let error {
                InlineError(message: error) { Task { await load() } }
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .task(id: DayKey.key(for: app.today?.date ?? Date())) { await load() }  // and again after midnight
        .onReceive(NotificationCenter.default.publisher(for: .drinkLoggedBySiri)) { _ in Task { await load() } }
    }

    private var header: some View {
        HStack {
            Label("Water & fluids", systemImage: "drop.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
            Spacer()
            Text(totalText).font(.subheadline.monospacedDigit()).foregroundStyle(over ? Theme.bad : .secondary)
            if showsLink {
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private var totalText: String {
        guard loaded else { return "–" }
        if let limit { return "\(unit.number(ml: total)) / \(unit.format(ml: limit)) limit" }
        if let goal { return "\(unit.number(ml: total)) / \(unit.format(ml: goal))" }
        return "\(unit.format(ml: total)) today"
    }

    private func load() async {
        guard let userId = Backend.shared.userId else { return }
        // Best effort: without them (or before migration 0015) the card works with the standard sizes and no goal.
        if !settings.isLoaded { Task { try? await settings.load() } }
        let day = Backend.dayInterval(Date())
        if day != shownDay {  // yesterday's drinks must not count as today's
            shownDay = day
            drinks = []
            loaded = false
        }
        do {
            let rows = try await Backend.shared.fluids(userId: userId, from: day.start, to: day.end)
            guard day == shownDay else { return }
            drinks = rows
            loaded = true
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }

    private func add(_ ml: Double) async {
        guard let userId = Backend.shared.userId else { return }
        await save(FluidLogRow(userId: userId, loggedAt: Date(), ml: ml))
    }

    private func save(_ row: FluidLogRow) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let saved = try await Backend.shared.insertFluid(row)
            unsaved = nil
            error = nil
            let isToday = shownDay.map { $0.start <= saved.loggedAt && saved.loggedAt < $0.end } ?? false
            if isToday, !drinks.contains(where: { $0.id == saved.id }) { drinks.append(saved) }
            onChange()
            if !loaded { await load() }
        } catch {
            unsaved = row
            self.error = error.localizedDescription
        }
    }

    private func undo(_ row: FluidLogRow) async {
        busy = true
        defer { busy = false }
        do {
            try await Backend.shared.deleteFluid(id: row.id)
            drinks.removeAll { $0.id == row.id }
            onChange()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
