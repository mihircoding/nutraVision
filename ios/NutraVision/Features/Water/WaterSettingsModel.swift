import Foundation
import NutraCore
import Observation

/// The goal and quick-add sizes of the signed-in person, shared by the Dashboard card and the water screen.
@Observable
@MainActor
final class WaterSettingsModel {
    static let shared = WaterSettingsModel()

    private var stored: WaterSettingsRow?
    private var owner: UUID?

    private init() {}

    var isLoaded: Bool { owner != nil && owner == Backend.shared.userId }
    /// Nothing before it's loaded, and never someone else's after the account changed.
    private var row: WaterSettingsRow? { isLoaded ? stored : nil }

    var goalMl: Int? { row?.goalMl }
    var sizes: [Int] { row.map { WaterSizes.cleaned($0.sizesMl) } ?? WaterSizes.standard }

    func aim(for profile: ProfileRow?) -> WaterAim {
        WaterAim(limitMl: profile?.fluidLimitMl, goalMl: goalMl.map(Double.init), conditions: profile?.conditions ?? [])
    }

    func load() async throws {
        guard let userId = Backend.shared.userId else { return }
        let fresh = try await Backend.shared.waterSettings(userId: userId)
        guard Backend.shared.userId == userId else { return }
        stored = fresh
        owner = userId
    }

    func save(goalMl: Int?, sizes: [Int]) async throws {
        guard let userId = Backend.shared.userId else { return }
        let new = WaterSettingsRow(userId: userId, goalMl: goalMl, sizesMl: WaterSizes.cleaned(sizes))
        try await Backend.shared.saveWaterSettings(new)
        guard Backend.shared.userId == userId else { return }
        stored = new
        owner = userId
    }
}
