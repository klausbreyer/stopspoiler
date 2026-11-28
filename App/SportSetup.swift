import FamilyControls
import ManagedSettings
import SafariServices
import SwiftUI

struct SportSetup: View {
    let sport: Sport
    @ObservedObject var model: TimelineModel
    let activate: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var chosen: Set<ApplicationToken>
    @State private var draft = FamilyActivitySelection(includeEntireCategory: false)
    @State private var picker = false
    @State private var settingsError: String?

    init(sport: Sport, model: TimelineModel, activate: Bool) {
        self.sport = sport
        self.model = model
        self.activate = activate
        _chosen = State(initialValue: model.apps(for: sport.id))
    }

    private var action: String {
        if !activate || model.state?.enabledSince[sport.id] != nil { return "Speichern" }
        return model.safariEnabled ? "Schutz aktivieren" : "Nur Apps schützen"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Safari") {
                    LabeledContent("Inhaltsblocker", value: model.safariEnabled ? "Eingeschaltet" : "Ausgeschaltet")
                    Text(sport.domains.joined(separator: ", ")).foregroundStyle(.secondary)
                    if !model.safariEnabled {
                        Text("Der Inhaltsblocker gehört zu StopSpoiler. Aktiviere ihn in den Safari-Erweiterungen für die Profile, die du nutzt.")
                        if #available(iOS 26.2, *) {
                            Button("Safari-Erweiterungen öffnen") {
                                SFSafariSettings.openExtensionsSettings(forIdentifiers: [SafariRules.identifier]) { error in
                                    settingsError = error?.localizedDescription
                                }
                            }
                        } else {
                            if #available(iOS 18, *) { Text("Einstellungen › Apps › Safari › Erweiterungen › StopSpoiler") }
                            else { Text("Einstellungen › Safari › Erweiterungen › StopSpoiler") }
                            Button("App-Einstellungen öffnen") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                        }
                        Button("Status prüfen") { model.reconcile() }
                    }
                    if let settingsError { Text(settingsError) }
                }
                Section {
                    if model.authorized { Label(model.simulated ? "Bildschirmzeit im Simulator" : "Bildschirmzeit erlaubt", systemImage: "checkmark") }
                    else { Button("Bildschirmzeit erlauben") { Task { await model.authorize() } } }
                } footer: { Text("Bildschirmzeit ermöglicht die App-Auswahl und startet den Schutz zum Termin, auch wenn StopSpoiler geschlossen ist.") }
                Section {
                    Button("Apps auswählen (\(chosen.count))") {
                        draft = FamilyActivitySelection(includeEntireCategory: false)
                        draft.applicationTokens = chosen
                        picker = true
                    }.disabled(!model.authorized)
                } header: { Text(sport.name) }
                footer: { Text("Die Auswahl gilt nur für diese Sportart und bleibt auf deinem iPhone. Ohne Auswahl schützt StopSpoiler nur die Safari-Websites.") }
                if let issue = model.issue { Text(issue).foregroundStyle(.secondary) }
            }
            .navigationTitle(activate ? "Schutz einrichten" : "Schutzauswahl")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action) {
                        if model.save(chosen, for: sport, enable: activate) { dismiss() }
                    }.disabled(activate && (!model.authorized || ((!model.safariEnabled || sport.domains.isEmpty) && chosen.isEmpty)))
                }
            }
            .sheet(isPresented: $picker) {
                NavigationStack {
                    FamilyActivityPicker(selection: $draft)
                        .navigationTitle("Einzelne Apps")
                        .navigationBarTitleDisplayMode(.inline)
                        .safeAreaInset(edge: .bottom) {
                            if !draft.categoryTokens.isEmpty || !draft.webDomainTokens.isEmpty {
                                Text("Wähle einzelne Apps. Entferne markierte Kategorien und Websites.")
                                    .font(.footnote).padding().background(.regularMaterial)
                            }
                        }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { picker = false } }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Übernehmen") { chosen = draft.applicationTokens; picker = false }
                                    .disabled(!draft.categoryTokens.isEmpty || !draft.webDomainTokens.isEmpty)
                            }
                        }
                }
            }
        }
    }
}
