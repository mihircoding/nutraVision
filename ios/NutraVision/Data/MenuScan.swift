import Foundation
import NutraCore
import Supabase

/// `analyze-menu` response.
struct MenuScanResult: Decodable, Equatable, Sendable {
    var isMenu: Bool
    /// "" when the menu doesn't show it.
    var restaurant: String
    /// The menu has more dishes than one scan reads.
    var moreDishes: Bool
    var dishes: [MenuDish]

    enum CodingKeys: String, CodingKey {
        case restaurant, dishes
        case isMenu = "is_menu"
        case moreDishes = "more_dishes"
    }
}

extension Backend {
    /// Sends the photo and nothing else; the dishes are ranked on the phone (`MenuRanking`).
    func analyzeMenu(jpeg: Data) async throws -> MenuScanResult {
        try await run { () async throws -> MenuScanResult in
            do {
                return try await client.functions.invoke("analyze-menu", options: .init(body: [
                    "image_base64": jpeg.base64EncodedString(),
                    "media_type": "image/jpeg",
                ]))
            } catch FunctionsError.httpError(let code, _) where code == 404 {
                throw BackendError.message("Menu scan isn't available on the server yet. Please try again later.")
            }
        }
    }
}

extension AppModel {
    /// The signed-in person and what they have eaten on `day` (today when nil).
    func menuDiner(day: DayModel?) -> MenuDiner {
        let day = day ?? today
        return MenuDiner(conditionIds: profile?.conditions ?? [], targets: targets, dailyGoalKcal: goalKcal(for: day),
                         consumed: day?.consumed ?? .zero, mineralLimits: profile?.mineralLimits ?? .none)
    }
}

extension FoodLogRow {
    /// A dish from a menu is an AI estimate from a photo, so it is saved like one, with the restaurant as the brand.
    init(dish: MenuDish, portion: Double, restaurant: String, userId: UUID, date: Date, meal: Meal, scanId: UUID) {
        let item = AnalyzedItem(name: dish.name, grams: dish.grams * portion,
                                confidence: AnalyzedItem.Confidence(rawValue: dish.confidence.rawValue) ?? .low,
                                source: .aiEstimate, nutrients: dish.nutrients.scaled(by: portion))
        self.init(analyzed: item, userId: userId, date: date, meal: meal, source: .photoAI, scanId: scanId)
        if !restaurant.isEmpty { brand = restaurant }
    }
}
