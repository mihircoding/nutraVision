import Accessibility
import NutraCore
import SwiftUI

/// Present as a sheet. Search, recent and favorite foods, saved meals, own foods and the diet plan, plus barcode and photo scan.
struct AddFoodView: View {
    let meal: Meal
    let date: Date
    /// Pick mode (plan editor): foods are chosen, not logged. Photo scan is hidden.
    var onPick: ((FoodItem, Double) -> Void)? = nil
    /// The same for the meal and recipe editor, which also keeps where a food came from.
    var onPickFood: ((SavedFood) -> Void)? = nil

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @Environment(\.dismiss) private var dismiss

    /// A food to show in a list, and how logging it is recorded.
    private struct Entry: Identifiable {
        var item: FoodItem
        var source: FoodSource
        /// The log or plan row it came from: two foods from a photo can match the same database entry.
        var rowId: UUID?
        /// The portion to offer: the last one, for a food from the diary.
        var servings = 1.0
        var id: String { rowId?.uuidString ?? "\(source.rawValue)/\(item.id)" }
    }

    private enum Segment: String, CaseIterable {
        case search = "Search", recent = "Recent", favorites = "Favorites", meals = "Meals & recipes", mine = "My Foods", plan = "Plan"
    }

    @State private var segment = Segment.search
    @State private var query = ""
    @State private var entries: [Entry] = []
    /// The foods usually eaten at this meal, shown above `entries` in Recent.
    @State private var usual: [Entry] = []
    /// The segment `entries` belongs to.
    @State private var shownSegment = Segment.search
    @State private var loading = false
    @State private var error: String?
    @State private var retryTick = 0
    @State private var showBarcode = false
    @State private var showPhoto = false
    @State private var showDescribe = false
    @State private var showLabel = false
    @State private var scanned: Entry?
    @State private var lookingUp = false
    /// Set while the visible error came from a barcode lookup, so Retry repeats that lookup.
    @State private var lastCode: String?
    @State private var customFailed = false
    /// The last barcode scan found nothing: offer to create the food instead of a pointless Retry.
    @State private var barcodeNotFound = false
    /// The food being added with its + button, and those that were.
    @State private var adding: String?
    @State private var added: Set<String> = []
    @State private var addedAny = false
    @State private var addError: String?

    private var picksOnly: Bool { onPick != nil || onPickFood != nil }

    private var search: String { query.trimmingCharacters(in: .whitespaces) }

    /// These load whole lists, filtered here; only Search and My Foods load again for every word.
    private var filtersHere: Bool { segment != .search && segment != .mine }

    private func matching(_ entries: [Entry]) -> [Entry] {
        filtersHere && !search.isEmpty ? entries.filter { $0.item.name.localizedCaseInsensitiveContains(search) } : entries
    }
    private var shown: [Entry] { matching(entries) }
    private var shownUsual: [Entry] { segment == .recent ? matching(usual) : [] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                segments
                if segment == .meals {
                    SavedMealsList(meal: meal, date: date, search: search, onLogged: { dismiss() }, onQuickAdd: { didQuickAdd() },
                                   onPick: picksOnly ? { picked($0) } : nil)
                } else {
                    list
                }
            }
            .navigationTitle(onPickFood != nil ? "Add a food" : "Add to \(meal.title)")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search foods")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(addedAny ? "Done" : "Cancel") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    if !picksOnly {
                        Button { showPhoto = true } label: { Image(systemName: "camera") }
                            .accessibilityLabel("Photo scan")
                    }
                    Button { showBarcode = true } label: { Image(systemName: "barcode.viewfinder") }
                        .accessibilityLabel("Scan barcode")
                    if !picksOnly {
                        Menu {
                            Button("Describe a meal", systemImage: "text.bubble") { showDescribe = true }
                            Button("Scan a nutrition label", systemImage: "doc.text.viewfinder") { showLabel = true }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("More ways to add")
                    }
                }
            }
            .task(id: "\(segment.rawValue)|\(filtersHere ? "" : query)|\(retryTick)") { await load() }
            .sheet(isPresented: $showBarcode) {
                BarcodeScanSheet { code in Task { await lookUp(code) } }
            }
            .sheet(isPresented: $showPhoto) {
                PhotoScanSheet(meal: meal, date: date, onLogged: { dismiss() })
            }
            .sheet(isPresented: $showDescribe) {
                DescribeMealSheet(meal: meal, date: date, onLogged: { dismiss() })
            }
            .sheet(isPresented: $showLabel) {
                LabelScanSheet(meal: meal, date: date, onLogged: { dismiss() })
            }
            .sheet(item: $scanned) { entry in
                NavigationStack {
                    detail(entry, onLogged: { scanned = nil; dismiss() })
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { scanned = nil } } }
                }
            }
            .alert("It wasn't added", isPresented: Binding(get: { addError != nil }, set: { if !$0 { addError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(addError ?? "")
            }
        }
    }

    private var segments: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Segment.allCases, id: \.self) { choice in
                    let selected = choice == segment
                    Button(choice.rawValue) { segment = choice }
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(selected ? Theme.accent2 : Color(.secondarySystemFill), in: Capsule())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .buttonStyle(.plain)
            .padding()
        }
    }

    private func detail(_ entry: Entry, onLogged: @escaping () -> Void) -> FoodDetailView {
        FoodDetailView(item: entry.item, meal: meal, date: date, source: entry.source, servings: entry.servings, onLogged: onLogged,
                       onPick: picksOnly ? { picked(SavedFood(item: $0, servings: $1, source: entry.source)) } : nil)
    }

    private func picked(_ food: SavedFood) {
        onPickFood?(food)
        onPick?(food.item, food.servings)
    }

    @ViewBuilder private var list: some View {
        List {
            if segment == .mine {
                NavigationLink("Create Food") { CreateFoodView(onSaved: { retryTick += 1 }) }
            }
            if let error {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error).foregroundStyle(Theme.bad).font(.footnote)
                    if !barcodeNotFound { Button("Retry") { retry() }.buttonStyle(.bordered) }
                }
                if barcodeNotFound {
                    // Unknown products are common (store brands, imports): let the user add it once.
                    NavigationLink {
                        CreateFoodView(onSaved: {
                            self.error = nil
                            barcodeNotFound = false
                            segment = .mine
                            retryTick += 1
                        })
                    } label: {
                        Label("Create this food", systemImage: "plus.circle")
                    }
                }
            } else if loading || lookingUp {
                ProgressView().frame(maxWidth: .infinity)
            } else if shown.isEmpty && shownUsual.isEmpty {
                Text(emptyText).foregroundStyle(.secondary)
            }
            if customFailed, error == nil {
                HStack {
                    Text("Couldn't load My Foods").font(.footnote).foregroundStyle(Theme.bad)
                    Spacer()
                    Button("Retry") { retryTick += 1 }.buttonStyle(.bordered)
                }
            }
            if !shownUsual.isEmpty {
                Section("Usual for \(meal.title.lowercased())") { ForEach(shownUsual) { row($0) } }
                if !shown.isEmpty { Section("Recent") { rows } }
            } else {
                rows
            }
        }
        .listStyle(.plain)
    }

    private var rows: some View { ForEach(shown) { row($0) } }

    private func row(_ entry: Entry) -> some View {
        NavigationLink {
            detail(entry, onLogged: { dismiss() })
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.item.name)
                    Text([entry.item.brand, SavedFood(item: entry.item, servings: entry.servings, source: entry.source).amount,
                          "\(Int((entry.item.perServing.kcal * entry.servings).rounded())) kcal"]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !picksOnly, segment == .recent || segment == .favorites {
                    Spacer()
                    QuickAddButton(name: entry.item.name, state: added.contains(entry.id) ? .added : adding == entry.id ? .adding : .ready) {
                        quickAdd(entry)
                    }
                    .disabled(adding != nil)
                }
            }
        }
        .swipeActions {
            if segment == .mine, let id = UUID(uuidString: entry.item.sourceRef) {
                Button(role: .destructive) { deleteCustomFood(id: id) } label: {
                    Label("Delete", systemImage: "trash")
                }
            } else if segment == .favorites {
                Button("Remove", systemImage: "star.slash") { removeFavorite(entry) }.tint(Theme.moderation)
            }
        }
    }

    private var emptyText: String {
        if segment == .mine && !search.isEmpty || !entries.isEmpty || !usual.isEmpty { return "No matching foods." }
        switch segment {
        case .search: return search.count < 2 ? "Type at least 2 characters to search." : "No foods found."
        case .recent: return "Foods you log will show up here."
        case .favorites: return "Open a food and tap its star to keep it here."
        case .meals: return ""  // has a list of its own
        case .mine: return "No custom foods yet."
        case .plan: return "No active diet plan. Start one from Conditions & Diet Plans."
        }
    }

    // MARK: Loading

    private func load() async {
        error = nil
        lastCode = nil
        customFailed = false
        barcodeNotFound = false
        if shownSegment != segment {
            entries = []
            usual = []
            shownSegment = segment
        }
        let q = search
        // A cancelled load leaves the spinner to the one that replaced it.
        defer { if !Task.isCancelled { loading = false } }
        do {
            switch segment {
            case .search:
                guard q.count >= 2 else { entries = []; return }
                loading = true  // from the first keystroke, or it says "No foods found." before looking
                try await Task.sleep(for: .milliseconds(400))  // debounce: a newer keystroke cancels this task
                var custom: [CustomFoodRow] = []
                do {
                    custom = try await Backend.shared.customFoods(matching: q)
                } catch {
                    if Task.isCancelled { return }  // stale search, not a failure
                    customFailed = true  // still show USDA/OFF results, with a Retry note
                }
                // Shown before the online search, and kept if it fails: the user's own foods don't depend on it.
                entries = custom.map(Self.entry(custom:))
                let found = try await Backend.shared.searchFoods(query: q)
                entries = custom.map(Self.entry(custom:)) + found.map { Entry(item: $0, source: .search) }
            case .recent:
                loading = true
                let logs = try await Backend.shared.recentLogs()
                let byId = Dictionary(logs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                let ranked = UsualFoods.rank(logs.map {
                    UsualFoods.Entry(id: $0.id, key: FoodKey.of(name: $0.name, brand: $0.brand), meal: $0.meal, date: $0.loggedAt)
                }, for: meal)
                usual = ranked.usual.compactMap { byId[$0] }.map(Self.entry(log:))
                entries = ranked.recent.prefix(40).compactMap { byId[$0] }.map(Self.entry(log:))
            case .favorites:
                loading = FoodLibrary.shared.favorites == nil
                try await FoodLibrary.shared.loadFavorites()
                entries = (FoodLibrary.shared.favorites ?? []).map(Self.entry(favorite:))
                // The last portion is a nicety: without it each is offered as one serving.
                guard !entries.isEmpty, let logs = try? await Backend.shared.recentLogs(), !Task.isCancelled else { return }
                entries = entries.map { entry in
                    var entry = entry
                    let key = FoodKey.of(name: entry.item.name, brand: entry.item.brand)
                    entry.servings = logs.first {
                        $0.servingDesc == entry.item.servingDesc && FoodKey.of(name: $0.name, brand: $0.brand) == key
                    }?.servings ?? 1
                    return entry
                }
            case .meals:
                return
            case .mine:
                loading = true
                entries = try await Backend.shared.customFoods(matching: q).map(Self.entry(custom:))
            case .plan:
                loading = true
                guard let userId = Backend.shared.userId else { return }
                let plan = try await Backend.shared.dietPlans(userId: userId).first { $0.isActive }
                entries = (plan?.meals.flatMap { $0.items } ?? []).map(Self.entry(plan:))
            }
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func lookUp(_ code: String) async {
        if segment == .meals { segment = .search }  // its own list has no room for the lookup's messages
        lookingUp = true
        lastCode = nil
        error = nil
        barcodeNotFound = false
        defer { lookingUp = false }
        do {
            if let product = try await Backend.shared.lookupBarcode(code).first {
                scanned = Entry(item: product, source: .barcode)
            } else {
                error = "No product found for barcode \(code)."
                barcodeNotFound = true
            }
        } catch {
            self.error = error.localizedDescription
            lastCode = code
        }
    }

    /// A barcode error retries the lookup; any other error reloads the current segment.
    private func retry() {
        if let code = lastCode { Task { await lookUp(code) } } else { retryTick += 1 }
    }

    // MARK: Changes

    private func quickAdd(_ entry: Entry) {
        guard let userId = Backend.shared.userId else { return }
        adding = entry.id
        let row = FoodLogRow(item: entry.item, userId: userId, date: date, meal: meal, servings: entry.servings, source: entry.source)
        Task {
            defer { adding = nil }
            do {
                try await app.addLogs([row])
                added.insert(entry.id)
                didQuickAdd()
                AccessibilityNotification.Announcement("Added \(entry.item.name) to \(meal.title)").post()
            } catch {
                addError = error.localizedDescription
            }
        }
    }

    private func didQuickAdd() {
        addedAny = true
        if let logDay { Task { try? await logDay.load() } }  // the next food is judged against a day that has this one
    }

    private func removeFavorite(_ entry: Entry) {
        Task {
            do {
                try await FoodLibrary.shared.setFavorite(SavedFood(item: entry.item, servings: 1, source: entry.source), false)
                entries.removeAll { $0.id == entry.id }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    // NutrientSource has no "manual" case; the placeholder only feeds FoodItem.id, and the log row records
    // its own FoodSource and source_ref.
    private func deleteCustomFood(id: UUID) {
        Task {
            do {
                try await Backend.shared.deleteCustomFood(id: id)
                entries.removeAll { $0.item.sourceRef == id.uuidString }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private static func entry(custom: CustomFoodRow) -> Entry {
        Entry(item: FoodItem(name: custom.name, brand: custom.brand, source: .usda, sourceRef: custom.id.uuidString,
                             servingDesc: custom.servingDesc, servingGrams: custom.servingGrams,
                             perServing: custom.perServing), source: .manual)
    }

    private static func entry(log: FoodLogRow) -> Entry {
        Entry(item: SavedFood(log: log).item, source: log.source, rowId: log.id, servings: log.servings)
    }

    private static func entry(favorite: FavoriteFoodRow) -> Entry {
        Entry(item: favorite.food.item, source: favorite.food.source, rowId: favorite.id)
    }

    private static func entry(plan: PlanItem) -> Entry {
        Entry(item: FoodItem(name: plan.name, brand: nil, source: .usda, sourceRef: plan.id.uuidString,
                             servingDesc: plan.servingDesc, servingGrams: plan.servingGrams,
                             perServing: plan.nutrients, missing: plan.nutrients.likelyMissing), source: .plan, rowId: plan.id)
    }
}
