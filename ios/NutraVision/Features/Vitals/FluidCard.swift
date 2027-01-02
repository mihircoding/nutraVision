import NutraCore
import SwiftUI

/// Today's drinks with one-tap amounts, against the patient's fluid limit when they have one
/// (common with kidney disease, heart failure and cirrhosis).
struct FluidCard: View {
    @Environment(AppModel.self) private var app
    @State private var drinks: [FluidLogRow] = []
    @State private var busy = false
    /// False until today's drinks arrive: a total that misses the earlier ones could hide going over a limit.
    @State private var loaded = false
    /// The day `drinks` belong to.
    @State private var shownDay: DateInterval?
    @State private var error: String?
    /// A drink that couldn't be saved. Retry sends the same row, so it's stored once even if only the reply was lost.
    @State private var unsaved: FluidLogRow?

    private static let amounts = [150, 250, 500]

    private var total: Double { drinks.reduce(0) { $0 + $1.ml } }
    private var limit: Double? { app.profile?.fluidLimitMl }
    private var over: Bool { limit.map { total > $0 } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Fluids", systemImage: "drop.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
                Spacer()
                Text(totalText).font(.subheadline.monospacedDigit()).foregroundStyle(over ? Theme.bad : .secondary)
            }
            if let limit {
                ProgressView(value: min(total, limit), total: limit)
                    .tint(over ? Theme.bad : .blue)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                ForEach(Self.amounts, id: \.self) { ml in
                    Button("+\(ml) ml") { Task { await add(Double(ml)) } }
                        .buttonStyle(.bordered).controlSize(.small).tint(.blue)
                        .accessibilityLabel("Add \(ml) milliliters")
                }
                Spacer()
                if let last = drinks.last {
                    Button { Task { await undo(last) } } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Undo last drink, \(Int(last.ml)) milliliters")
                }
            }
            .disabled(busy || unsaved != nil)
            if over, let limit {
                Text("Over your daily limit of \(Int(limit)) ml.").font(.caption).foregroundStyle(Theme.bad)
            }
            if let unsaved {
                InlineError(message: "\(Int(unsaved.ml)) ml isn't saved yet. \(error ?? "")") { Task { await save(unsaved) } }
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

    private var totalText: String {
        guard loaded else { return "–" }
        let t = Int(total.rounded())
        if let limit { return "\(t) / \(Int(limit)) ml" }
        return "\(t) ml today"
    }

    private func load() async {
        guard let userId = Backend.shared.userId else { return }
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
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
