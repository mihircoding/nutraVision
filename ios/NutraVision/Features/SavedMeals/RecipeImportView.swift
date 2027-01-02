import NutraCore
import SwiftUI

/// Imports a recipe's ingredients from a web page or pasted text into My recipes. Present as a sheet.
struct RecipeImportView: View {
    private enum Way: String, CaseIterable { case link = "Link", text = "Text" }

    @Environment(\.dismiss) private var dismiss
    @State private var way = Way.link
    @State private var link = ""
    @State private var text = ""
    @State private var task: Task<Void, Never>?
    @State private var error: String?
    @State private var model: RecipeImportModel?
    @State private var saving = false
    @State private var confirmingDiscard = false

    private var isLoading: Bool { task != nil }

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    RecipeImportReview(model: model, saving: $saving) { dismiss() }
                } else {
                    form
                }
            }
            .navigationTitle("Import a recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if model == nil { dismiss() } else { confirmingDiscard = true } }.disabled(saving)
                }
            }
            .confirmationDialog("Discard this recipe?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard recipe", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(model != nil || saving)
        .onDisappear {
            task?.cancel()
            model?.stop()
        }
    }

    private var form: some View {
        Form {
            Section {
                Picker("Import from", selection: $way) {
                    ForEach(Way.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(isLoading)
            }
            switch way {
            case .link: linkSection
            case .text: textSection
            }
            if let error {
                Section { Text(error).font(.footnote).foregroundStyle(Theme.bad).accessibilityIdentifier("recipe-import-error") }
            }
        }
        .onChange(of: way) { error = nil }
        .keyboardDoneButton()
    }

    private var linkSection: some View {
        Section {
            TextField("Link to the recipe", text: $link)
                .keyboardType(.URL).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.go).onSubmit(fetch)
                .disabled(isLoading)
            if isLoading {
                HStack {
                    ProgressView()
                    Text("Reading the page").foregroundStyle(.secondary)
                    Spacer()
                    Button("Stop") { task?.cancel(); task = nil }.buttonStyle(.borderless)
                }
            } else {
                Button(error == nil ? "Get ingredients" : "Try again", action: fetch)
                    .disabled(link.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } footer: {
            Text("Your iPhone opens this page itself, so the site sees a visit from it. NutraVision takes the name, servings and ingredients, and keeps the link for the steps and photos.")
        }
    }

    private var textSection: some View {
        Section {
            TextEditor(text: $text).frame(minHeight: 180)
                .accessibilityLabel("Ingredients").accessibilityIdentifier("recipe-import-text")
            Button("Read ingredients", action: read).disabled(text.allSatisfy(\.isWhitespace))
        } footer: {
            Text("Paste or type one ingredient per line, such as \"2 cups flour\". A name and \"Serves 4\" above them are read too.")
        }
    }

    private func fetch() {
        guard !isLoading else { return }
        error = nil
        guard let url = RecipeLink.url(from: link) else {
            error = RecipeImportError.badLink.localizedDescription
            return
        }
        task = Task {
            do {
                let recipe = try await RecipeDownload.recipe(at: url)
                if !Task.isCancelled { show(recipe, source: url) }
            } catch {
                // Stopped by the person, who may have started another one since.
                if Task.isCancelled { return }
                self.error = error.localizedDescription
            }
            if !Task.isCancelled { task = nil }
        }
    }

    private func read() {
        error = nil
        // Only a link in there: it belongs under Link.
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).contains(where: \.isWhitespace), text.contains("://") {
            (link, text, way) = (text.trimmingCharacters(in: .whitespacesAndNewlines), "", .link)
            return
        }
        let recipe = ImportedRecipe(pasted: text)
        if recipe.lines.isEmpty { error = RecipeImportError.noLines.localizedDescription } else { show(recipe, source: nil) }
    }

    private func show(_ recipe: ImportedRecipe, source: URL?) {
        let found = RecipeImportModel(recipe, source: source)
        model = found
        found.lookUp()
    }
}
