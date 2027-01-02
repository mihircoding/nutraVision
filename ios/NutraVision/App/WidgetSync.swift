import NutraCore
import SwiftUI

/// Keeps the widgets in step with the signed-in person's day. Needs `AppModel` in the environment.
struct WidgetSync: ViewModifier {
    @Environment(AppModel.self) private var app

    private enum Status: Equatable {
        case loading
        /// Today's totals haven't arrived; the widgets keep the last ones, if they are this person's.
        case waiting(UUID)
        case ready(WidgetSnapshot)
    }

    func body(content: Content) -> some View {
        content.onChange(of: status, initial: true) { old, new in
            switch new {
            case .ready(let snapshot): WidgetStore.save(snapshot)
            case .waiting(let id): if WidgetStore.load()?.owner != id { WidgetStore.save(WidgetSnapshot(.settingUp)) }
            // Loading at launch keeps what is there. Loading later means that another account is taking over.
            case .loading: if old != .loading { WidgetStore.save(WidgetSnapshot(.signedOut)) }
            }
        }
    }

    private var status: Status {
        switch app.phase {
        case .loading: return .loading
        case .signedOut: return .ready(WidgetSnapshot(.signedOut))
        case .secondStep, .doctor: return .ready(WidgetSnapshot(.doctor))
        case .onboarding: return .ready(WidgetSnapshot(.settingUp))
        case .patient:
            guard let profile = app.profile else { return .loading }
            guard let today = app.today, today.loaded else { return .waiting(profile.id) }
            let plan = IntakePlan(targets: app.targets, mineralLimits: profile.mineralLimits, conditions: profile.conditions,
                                  sex: profile.sex)
            return .ready(WidgetSnapshot(owner: profile.id, day: today.date, foods: today.logs.map(\.total),
                                         exerciseKcal: app.countedExerciseKcal(for: today), plan: plan, goals: profile.dayGoals))
        }
    }
}
