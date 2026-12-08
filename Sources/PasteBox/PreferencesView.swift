import AppKit
import PasteBoxCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings and snippets shared by the menus (AppDelegate) and the Preferences window.
final class AppModel: ObservableObject {
    @Published var snippets: SnippetLibrary { didSet { onSnippetsChange(snippets) } }
    @Published var excluded: [String] { didSet { UserDefaults.standard.set(excluded, forKey: "excludedBundleIDs") } }
    @Published var autoPaste: Bool { didSet { UserDefaults.standard.set(autoPaste, forKey: "autoPaste") } }
    @Published var historyLimit: Int {
        didSet {
            UserDefaults.standard.set(historyLimit, forKey: "historyLimit")
            onLimitChange(historyLimit)
        }
    }
    // View state lives here instead of @State: on the macOS 27 SDK @State is a macro whose plugin ships only with full Xcode.
    @Published var accessibilityTrusted = Paster.ensureAccessibility(prompt: false)
    @Published var selection: Snippet.ID?
    @Published var renaming: SnippetFolder.ID?
    @Published var newName = ""
    @Published var message: String?
    var onSnippetsChange: (SnippetLibrary) -> Void = { _ in }
    var onLimitChange: (Int) -> Void = { _ in }
    var onClearHistory: () -> Void = {}

    init(snippets: SnippetLibrary) {
        self.snippets = snippets
        excluded = UserDefaults.standard.stringArray(forKey: "excludedBundleIDs") ?? []
        autoPaste = UserDefaults.standard.bool(forKey: "autoPaste")
        historyLimit = UserDefaults.standard.integer(forKey: "historyLimit")
    }
}

struct PreferencesView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView {
            GeneralTab(model: model).tabItem { Text("General") }
            ExcludedAppsTab(model: model).tabItem { Text("Excluded Apps") }
            SnippetsTab(model: model).tabItem { Text("Snippets") }
        }
        .padding()
        .frame(minWidth: 620, minHeight: 420)
    }
}

private struct GeneralTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Stepper("History size: \(model.historyLimit)", value: $model.historyLimit, in: 5...200)
            Toggle("Paste automatically", isOn: $model.autoPaste)
            HStack {
                Text(model.accessibilityTrusted ? "Accessibility access: allowed." : "Accessibility access: not allowed. Chosen clips are copied but not pasted.")
                Button("Open Accessibility Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
            Button("Clear History") { model.onClearHistory() }
        }
        // Re-check when the user comes back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.accessibilityTrusted = Paster.ensureAccessibility(prompt: false)
        }
    }
}

private struct ExcludedAppsTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading) {
            Text("PasteBox does not record clips copied while these apps are frontmost.")
            List {
                ForEach(model.excluded, id: \.self) { bundleID in
                    HStack {
                        Text(bundleID)
                        Spacer()
                        Button("Remove") { model.excluded.removeAll { $0 == bundleID } }
                    }
                }
            }
            Button("Add App…", action: addApp)
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier,
              !model.excluded.contains(bundleID) else { return }
        model.excluded.append(bundleID)
    }
}

private struct SnippetsTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading) {
            HSplitView {
                VStack(alignment: .leading) {
                    snippetList
                    HStack {
                        Button("New Folder") { model.snippets.folders.append(SnippetFolder(name: "New Folder", snippets: [])) }
                        Button("New Snippet", action: addSnippet)
                    }
                }
                .frame(minWidth: 220)
                editor.frame(minWidth: 280)
            }
            HStack {
                Button("Import…", action: importSnippets)
                Button("Export…", action: exportSnippets)
                if let message = model.message { Text(message).foregroundColor(.red) }
            }
        }
        .alert("Rename Folder", isPresented: Binding(get: { model.renaming != nil }, set: { if !$0 { model.renaming = nil } })) {
            TextField("Name", text: $model.newName)
            Button("Rename") {
                if let index = model.snippets.folders.firstIndex(where: { $0.id == model.renaming }) {
                    model.snippets.folders[index].name = model.newName
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var snippetList: some View {
        List(selection: $model.selection) {
            ForEach($model.snippets.folders) { $folder in
                Section {
                    ForEach(folder.snippets) { snippet in
                        Text(snippet.title.isEmpty ? "Untitled" : snippet.title)
                            .contextMenu { snippetMenu(snippet, in: folder) }
                            .tag(snippet.id)
                    }
                    .onMove { $folder.wrappedValue.snippets.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text(folder.name).contextMenu {
                        Button("Rename…") {
                            model.newName = folder.name
                            model.renaming = folder.id
                        }
                        Button("Delete Folder") { model.snippets.folders.removeAll { $0.id == folder.id } }
                    }
                }
            }
        }
    }

    @ViewBuilder private func snippetMenu(_ snippet: Snippet, in folder: SnippetFolder) -> some View {
        Menu("Move to") {
            ForEach(model.snippets.folders.filter { $0.id != folder.id }) { target in
                Button(target.name) { model.snippets.moveSnippet(id: snippet.id, toFolder: target.id) }
            }
        }
        .disabled(model.snippets.folders.count < 2)
        Button("Delete") {
            if let index = model.snippets.folders.firstIndex(where: { $0.id == folder.id }) {
                model.snippets.folders[index].snippets.removeAll { $0.id == snippet.id }
            }
        }
    }

    @ViewBuilder private var editor: some View {
        if let snippet = binding(for: model.selection) {
            VStack(alignment: .leading) {
                TextField("Title", text: snippet.title)
                if let png = snippet.wrappedValue.imagePNG, let image = NSImage(data: png) {
                    Image(nsImage: image).resizable().scaledToFit()
                } else {
                    TextEditor(text: snippet.text)
                }
            }
            .id(model.selection)
        } else {
            Text("Select a snippet to edit it.")
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Looks the snippet up by id on every access, so deleting or moving it never leaves a stale index.
    private func binding(for id: Snippet.ID?) -> Binding<Snippet>? {
        guard let id, let current = model.snippets.folders.flatMap(\.snippets).first(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { model.snippets.folders.flatMap(\.snippets).first { $0.id == id } ?? current },
            set: { newValue in
                guard let f = model.snippets.folders.firstIndex(where: { folder in folder.snippets.contains { $0.id == id } }),
                      let s = model.snippets.folders[f].snippets.firstIndex(where: { $0.id == id }) else { return }
                model.snippets.folders[f].snippets[s] = newValue
            }
        )
    }

    private func addSnippet() {
        if model.snippets.folders.isEmpty {
            model.snippets.folders.append(SnippetFolder(name: "General", snippets: []))
        }
        // New snippets go into the folder of the current selection, else the first folder.
        let index = model.snippets.folders.firstIndex { folder in folder.snippets.contains { $0.id == model.selection } } ?? 0
        let snippet = Snippet(title: "New Snippet", text: "")
        model.snippets.folders[index].snippets.append(snippet)
        model.selection = snippet.id
    }

    private func importSnippets() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let (imported, skipped) = try SnippetLibrary.importingAny(Data(contentsOf: url))
            model.snippets.merge(imported)
            model.message = skipped == 0 ? nil : "Imported. Skipped \(skipped) empty clip(s) with no text or image."
        } catch {
            model.message = "Could not import \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    private func exportSnippets() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Snippets.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.snippets.exportData().write(to: url, options: .atomic)
            model.message = nil
        } catch {
            model.message = "Could not export snippets: \(error.localizedDescription)"
        }
    }
}
