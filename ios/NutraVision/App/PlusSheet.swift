import NutraCore
import SwiftUI

/// The ＋ tab's quick-add sheet.
struct PlusSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var glassesMode: GlassesSource?
    @State private var showPhoto = false
    @State private var showMenu = false
    @State private var showDescribe = false
    @State private var showLabel = false
    @State private var showBarcode = false
    @State private var showSearch = false
    @State private var showMeals = false
    @State private var showExercise = false
    @State private var showWeight = false
    @State private var showQuickAdd = false
    @State private var scanned: FoodItem?
    @State private var lookingUp = false
    @State private var error: String?
    @State private var lastCode: String?
    @State private var barcodeNotFound = false

    private var meal: Meal { MealSlot.meal(at: Date()) }

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    Section {
                        Text(error).font(.footnote).foregroundStyle(Theme.bad)
                        if let lastCode {
                            Button("Retry") { Task { await lookUp(lastCode) } }.buttonStyle(.bordered)
                        }
                        if barcodeNotFound {
                            NavigationLink {
                                CreateFoodView(onSaved: { self.error = nil; barcodeNotFound = false })
                            } label: {
                                Label("Create this food", systemImage: "plus.circle")
                            }
                        }
                    }
                }
                if lookingUp { ProgressView().frame(maxWidth: .infinity) }
                #if canImport(MWDATCore)
                Menu {
                    Button("Meta glasses", systemImage: "eyeglasses") { glassesMode = .glasses }
                    Button("Phone camera", systemImage: "iphone") { glassesMode = .phone }
                } label: {
                    Label("Glasses Mode", systemImage: "eyeglasses")
                }
                #else
                Button { glassesMode = .phone } label: { Label("Hands-free scan", systemImage: "mic.fill") }
                #endif
                Button { showPhoto = true } label: { Label("Photo scan", systemImage: "camera") }
                Button { showDescribe = true } label: { Label("Describe a meal", systemImage: "text.bubble") }
                Button { showLabel = true } label: { Label("Scan a nutrition label", systemImage: "doc.text.viewfinder") }
                Button { showMenu = true } label: { Label("Menu scan", systemImage: "menucard") }
                Button { showBarcode = true } label: { Label("Barcode", systemImage: "barcode.viewfinder") }
                Button { showSearch = true } label: { Label("Search food", systemImage: "magnifyingglass") }
                Button { showMeals = true } label: { Label("My meals & recipes", systemImage: "takeoutbag.and.cup.and.straw") }
                Button { showQuickAdd = true } label: { Label("Quick add calories", systemImage: "bolt") }
                Button { showExercise = true } label: { Label("Log exercise", systemImage: "figure.run") }
                Button { showWeight = true } label: { Label("Log weight", systemImage: "scalemass") }
            }
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fullScreenCover(item: $glassesMode, onDismiss: { dismiss() }) { mode in
                GlassesModeView(useGlasses: mode == .glasses)
            }
            .sheet(isPresented: $showPhoto) {
                PhotoScanSheet(meal: meal, date: Date(), onLogged: { dismiss() })
            }
            .sheet(isPresented: $showDescribe) {
                DescribeMealSheet(meal: meal, date: Date(), onLogged: { dismiss() })
            }
            .sheet(isPresented: $showLabel) {
                LabelScanSheet(meal: meal, date: Date(), onLogged: { dismiss() })
            }
            .sheet(isPresented: $showMenu) {
                MenuScanSheet(meal: meal, date: Date(), onLogged: { dismiss() })
            }
            .sheet(isPresented: $showBarcode) {
                BarcodeScanSheet { code in Task { await lookUp(code) } }
            }
            .sheet(isPresented: $showSearch) {
                AddFoodView(meal: meal, date: Date())
            }
            .sheet(isPresented: $showMeals) {
                NavigationStack {
                    SavedMealsView()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showMeals = false } } }
                }
            }
            .sheet(isPresented: $showExercise) {
                LogExerciseView(date: Date()) { dismiss() }
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddView(date: Date()) { dismiss() }
            }
            .sheet(isPresented: $showWeight) {
                LogWeightView { dismiss() }
            }
            .sheet(item: $scanned) { item in
                NavigationStack {
                    FoodDetailView(item: item, meal: meal, date: Date(), source: .barcode,
                                   onLogged: { scanned = nil; dismiss() })
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { scanned = nil } } }
                }
            }
        }
        // From a widget or Siri.
        .onAddRequest { link in
            switch link {
            case .food: showSearch = true
            case .barcode: showBarcode = true
            case .photo: showPhoto = true
            case .menu: showMenu = true
            }
        }
    }

    private func lookUp(_ code: String) async {
        lookingUp = true
        error = nil
        lastCode = nil
        barcodeNotFound = false
        defer { lookingUp = false }
        do {
            if let product = try await Backend.shared.lookupBarcode(code).first {
                scanned = product
            } else {
                error = "No product found for barcode \(code)."
                barcodeNotFound = true
            }
        } catch {
            self.error = error.localizedDescription
            lastCode = code
        }
    }
}
