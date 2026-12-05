import SwiftUI

private enum Decision: Identifiable {
    case release(ProtectionWindow), disable(String, String)
    var id: String {
        switch self {
        case .release(let window): window.id
        case .disable(let id, _): id
        }
    }
    var title: String {
        switch self {
        case .release(let window): "\(window.event.title) freigeben?"
        case .disable(_, let name): "\(name) ausschalten?"
        }
    }
}

struct TimelineView: View {
    @ObservedObject var model: TimelineModel
    @State private var decision: Decision?
    @State private var setup: Sport?
    private var next: [ProtectionWindow] { model.state?.upcoming(at: model.evaluatedAt) ?? [] }

    var body: some View {
        NavigationStack {
            List {
                if let state = model.state {
                    if let issue = model.issue { Label(issue, systemImage: "exclamationmark.triangle") }
                    if model.safariFailed {
                        Section {
                            Text("Safari hat die geänderten Regeln noch nicht übernommen.")
                            Button("Safari-Regeln erneut laden") { model.reconcile() }
                        }
                    }
                    if !state.enabledSince.isEmpty && (!model.safariEnabled || !model.authorized) {
                        Section {
                            Button {
                                setup = state.catalog.sports.first { state.enabledSince[$0.id] != nil }
                            } label: {
                                Label(!model.authorized ? "Bildschirmzeit einrichten" : "Safari-Schutz einrichten", systemImage: "gearshape")
                            }
                        }
                    }
                    if !state.active.isEmpty {
                        Section("Gestartete Sessions") {
                            ForEach(state.active.sorted { $0.event.startsAt > $1.event.startsAt }) { window in
                                VStack(alignment: .leading, spacing: 8) {
                                    SessionRow(window: window, active: model.safariApplied && model.authorized)
                                    Text(model.safariEnabled && model.safariApplied ? "Safari: " + window.domains.joined(separator: ", ") : "Safari-Schutz ausstehend")
                                        .font(.footnote).foregroundStyle(.secondary)
                                    if !model.apps(for: window.sportID).isEmpty {
                                        Text("Ausgewählte Apps: \(model.apps(for: window.sportID).count)")
                                            .font(.footnote)
                                    }
                                    Button { decision = .release(window) } label: {
                                        Text("Freigeben")
                                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                            .contentShape(Rectangle())
                                    }
                                        .buttonStyle(.borderless)
                                        .accessibilityIdentifier("release-" + window.event.id)
                                }.padding(.vertical, 4)
                            }
                        }
                    }
                    if !next.isEmpty {
                        Section {
                            ForEach(next.prefix(4)) { SessionRow(window: $0, active: false) }
                            if next.count > 4 {
                                NavigationLink("Alle Starts anzeigen") {
                                    List(next) { SessionRow(window: $0, active: false) }.navigationTitle("Alle Starts")
                                }
                            }
                        } header: { Text("Nächste Starts") }
                        footer: { Text("Ab jedem Start bleiben die Einträge der Sperrliste bis zu deiner Freigabe gesperrt. Zeiten in \(TimeZone.current.identifier).") }
                    } else if !state.enabledSince.isEmpty {
                        Text("Keine weiteren Starts im Kalender.").foregroundStyle(.secondary)
                    }
                    Section {
                        ForEach(state.catalog.sports) { sport in
                            Toggle(isOn: Binding(get: { state.enabledSince[sport.id] != nil }, set: { enabled in
                                if enabled {
                                    if state.selectedApps?[sport.id] != nil && model.authorized && model.safariEnabled {
                                        _ = model.save(model.apps(for: sport.id), for: sport, enable: true)
                                    } else { setup = sport }
                                }
                                else { decision = .disable(sport.id, sport.name) }
                            })) { Text(sport.name) }
                            .disabled(model.busy)
                            .accessibilityIdentifier("sport-" + sport.id)
                            NavigationLink { SportDetail(sport: sport, model: model) } label: {
                                Label("Sperrliste und Termine", systemImage: "list.bullet")
                                    .font(.subheadline)
                            }.accessibilityIdentifier("details-" + sport.id)
                        }
                        // A removed sport can still have an active lock or subscription.
                        ForEach(state.enabledSince.keys.filter { id in !state.catalog.sports.contains { $0.id == id } }.sorted(), id: \.self) { id in
                            Button("\(id) ausschalten") { decision = .disable(id, id) }
                        }
                    } header: { Text("Meine Sportarten") }
                    footer: {
                        if state.enabledSince.isEmpty {
                            Text("Wähle eine Sportart. Der Schutz berücksichtigt auch die heutigen Starts.")
                        }
                    }
                    if state.enabledSince.isEmpty, let first = state.windows.first(where: { $0.event.startsAt > model.now }) {
                        Section("Nächster Start im Kalender") { SessionRow(window: first, active: false) }
                    }
                    if model.usesFixture {
                        Label("Bildschirmzeit wird im Simulator nachgebildet.", systemImage: "iphone")
                            .foregroundStyle(.secondary).font(.footnote)
                    }
                    Section {
                        if let message = model.downloadIssue { Text(message).font(.footnote) }
                        if !model.usesFixture {
                            LabeledContent("Kalender", value: state.fetchedAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Mitgeliefert")
                                .font(.footnote)
                        }
                    }
                } else if let issue = model.issue {
                    ContentUnavailableView("Kalender nicht verfügbar", systemImage: "calendar.badge.exclamationmark", description: Text(issue))
                } else {
                    ProgressView("Kalender laden")
                }
            }
            .navigationTitle("Zeitleiste")
            .sheet(item: $setup) { sport in
                SportSetup(sport: sport, model: model, activate: true)
            }
            .refreshable { await model.refresh(force: true) }
            .task(id: next.first?.event.startsAt) { await model.waitForNextStart(next.first?.event.startsAt) }
            .alert(item: $decision) { item in
                switch item {
                case .release(let window):
                    Alert(title: Text(item.title), message: Text("Der Schutz für diese Session endet sofort. Andere Sessions behalten ihren Schutz."),
                          primaryButton: .destructive(Text("Jetzt freigeben")) { model.reconcile { $0.release(window.id) } },
                          secondaryButton: .cancel(Text("Abbrechen")))
                case .disable(let id, _):
                    Alert(title: Text(item.title), message: Text("Alle Sperren für diese Sportart enden. Künftige Starts lösen keinen Schutz mehr aus."),
                          primaryButton: .destructive(Text("Ausschalten")) { model.reconcile { $0.disable(id) } },
                          secondaryButton: .cancel(Text("Abbrechen")))
                }
            }
        }
    }
}

private struct SessionRow: View {
    let window: ProtectionWindow
    let active: Bool
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(window.event.title).font(.headline)
                Text("\(window.sportName) · \(window.event.meeting)").font(.subheadline)
                Text(window.event.startsAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: active ? "lock.fill" : "clock")
                .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        }.accessibilityElement(children: .combine)
    }
}

private struct SportDetail: View {
    let sport: Sport
    @ObservedObject var model: TimelineModel
    @State private var editing = false
    @State private var needsSetup = false
    var body: some View {
        List {
            Section("Websites") {
                ForEach(sport.domains, id: \.self) { Text($0) }
            }
            Section("Apps auf diesem iPhone") {
                Button("Apps auswählen (\(model.apps(for: sport.id).count))") {
                    if model.authorized { editing = true } else { needsSetup = true }
                }
                if let issue = model.issue { Text(issue).font(.footnote) }
            }
            Section("Termine") {
                ForEach(sport.events.sorted { $0.startsAt < $1.startsAt }.filter { ($0.endsAt ?? $0.startsAt) >= Calendar.current.startOfDay(for: model.now) }) { session in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(session.title) · \(session.meeting)").font(.headline)
                        Text(session.startsAt.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                    }
                }
            }
            if !model.usesFixture { Link("Sportliste auf GitHub", destination: Catalog.source(sport.id)) }
        }.navigationTitle(sport.name)
        .sheet(isPresented: $editing) {
            IndividualAppPicker(tokens: model.apps(for: sport.id)) { tokens in
                _ = model.save(tokens, for: sport, enable: false)
            }
        }
        .sheet(isPresented: $needsSetup) { SportSetup(sport: sport, model: model, activate: false) }
    }
}
