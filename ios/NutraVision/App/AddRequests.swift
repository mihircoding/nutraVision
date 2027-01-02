import NutraCore
import Observation
import SwiftUI
import UIKit

/// An add screen asked for from outside the app, by a widget or Siri. It is only ever opened: nothing is logged until the
/// person does it there. `PatientTabs` opens the Add sheet and `PlusSheet` the screen; signed out, nothing happens.
@Observable
@MainActor
final class AddRequests {
    static let shared = AddRequests()

    private(set) var link: AddLink?
    @ObservationIgnored private var asked = Date.distantPast

    func open(_ link: AddLink) {
        asked = Date()
        self.link = link
    }

    /// The request, once. After two minutes (a slow start, a sign-in) it would only surprise.
    func take() -> AddLink? {
        defer { link = nil }
        return Date().timeIntervalSince(asked) < 120 ? link : nil
    }

    /// How many sheets and full-screen covers are open.
    fileprivate static var openSheets: Int {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var top = windows.first(where: \.isKeyWindow)?.rootViewController
        var count = 0
        while let next = top?.presentedViewController {
            top = next
            count += 1
        }
        return count
    }
}

extension View {
    /// For the tabs: opens the Add sheet for a request.
    func opensAddSheet(_ showing: Binding<Bool>) -> some View {
        onChange(of: AddRequests.shared.link, initial: true) { _, link in
            guard link != nil, !showing.wrappedValue else { return }
            if AddRequests.openSheets == 0 {
                showing.wrappedValue = true
            } else {
                _ = AddRequests.shared.take()  // another screen is open, maybe half filled in: leave it alone
            }
        }
    }

    /// For the Add sheet: opens the screen asked for.
    func onAddRequest(_ open: @escaping @MainActor (AddLink) -> Void) -> some View {
        task(id: AddRequests.shared.link) {
            guard AddRequests.shared.link != nil else { return }
            try? await Task.sleep(for: .milliseconds(600))  // a sheet that is still sliding in can't open another
            guard !Task.isCancelled, let link = AddRequests.shared.take(), AddRequests.openSheets <= 1 else { return }
            open(link)
        }
    }
}
