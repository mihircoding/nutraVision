import Foundation

/// The weight of a deleted weigh-in that may still be the profile weight. Kept until the profile is put right: once the
/// row is gone, a lost connection would otherwise leave the wrong weight setting the calorie target for good.
enum DroppedWeight {
    private static func key(_ userId: UUID) -> String { "droppedWeight.\(userId.uuidString)" }

    static func remember(_ kg: Double, userId: UUID) { UserDefaults.standard.set(kg, forKey: key(userId)) }
    static func forget(userId: UUID) { UserDefaults.standard.removeObject(forKey: key(userId)) }
    static func kg(userId: UUID) -> Double? { UserDefaults.standard.object(forKey: key(userId)) as? Double }
}
