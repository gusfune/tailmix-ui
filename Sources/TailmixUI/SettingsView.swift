import SwiftUI
import UniformTypeIdentifiers

private enum Pane: String, CaseIterable, Identifiable {
  case profiles = "Profiles"
  case routes = "IP routes"
  case dns = "DNS routes"
  case updates = "tailmix updates"
  case backup = "Backup"
  case privacy = "Privacy"
  case about = "About"

  var id: Self { self }

  var icon: String {
    switch self {
    case .profiles: "person.2"
    case .routes: "point.3.connected.trianglepath.dotted"
    case .dns: "globe"
    case .updates: "arrow.down.circle"
    case .backup: "externaldrive"
    case .privacy: "hand.raised"
    case .about: "info.circle"
    }
  }
}

struct SettingsView: View {
  let store: TailmixStore
  let updater: AppUpdater
  @State private var section: Pane = .profiles

  var body: some View {
    NavigationSplitView {
      List(Pane.allCases, selection: $section) { item in
        Label(item.rawValue, systemImage: item.icon)
      }
      .navigationSplitViewColumnWidth(170)
    } detail: {
      VStack(spacing: 0) {
        switch section {
        case .profiles: ProfilesPane(store: store)
        case .routes: RoutesPane(store: store)
        case .dns: DNSPane(store: store)
        case .updates: UpdatesPane(store: store)
        case .backup: BackupPane(store: store)
        case .privacy: PrivacyPane()
        case .about: AboutPane(tailmixVersion: store.update?.currentVersion, updater: updater)
        }
        if let error = store.lastError {
          Text(error)
            .font(.callout)
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
        Divider()
        LockBar(store: store)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(10)
      }
      .navigationTitle(section.rawValue)
      .toolbar {
        ToolbarItem {
          Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.refresh() } }
        }
      }
    }
  }
}

private struct ProfilesPane: View {
  let store: TailmixStore

  var body: some View {
    Table(store.status?.profiles ?? []) {
      TableColumn("Enabled") { profile in
        Toggle("", isOn: Binding(get: { profile.enabled }, set: { store.setEnabled(profile, $0) }))
          .labelsHidden()
      }
      .width(60)
      TableColumn("Name", value: \.name)
      TableColumn("Tailnet") { Text($0.magicDnsSuffix ?? "-") }
      TableColumn("Status") { Text($0.runtimeState ?? "-") }
      TableColumn("Peers") { Text($0.peerCount.map(String.init) ?? "-") }.width(50)
      TableColumn("Accept routes") { profile in
        Toggle("", isOn: Binding(get: { profile.acceptAllRoutes ?? false }, set: { store.setAcceptAllRoutes(profile, $0) }))
          .labelsHidden()
      }
      TableColumn("Accept DNS") { profile in
        Toggle("", isOn: Binding(get: { profile.acceptAllDnsRoutes ?? false }, set: { store.setAcceptAllDNS(profile, $0) }))
          .labelsHidden()
      }
      TableColumn("") { profile in
        Button("Restart") { store.restart(profile) }
      }
      .width(70)
    }
    .disabled(store.isBusy)
  }
}

private struct RoutesPane: View {
  let store: TailmixStore

  var body: some View {
    VStack(spacing: 0) {
      Table(store.status?.ipRoutes?.bindings ?? []) {
        TableColumn("Prefix", value: \.prefix)
        TableColumn("Profile", value: \.profileName)
        TableColumn("Advertised by") { Text($0.primaryRouter ?? "-") }
        TableColumn("State") { Text($0.state ?? "-") }
        TableColumn("") { binding in
          Button("Unbind") { store.unbindRoute(binding) }
        }
        .width(70)
      }
      BindForm(placeholder: "10.0.0.0/8", profiles: store.status?.profiles ?? [], onBind: store.bindRoute)
    }
    .disabled(store.isBusy)
  }
}

private struct DNSPane: View {
  let store: TailmixStore

  var body: some View {
    VStack(spacing: 0) {
      Table(store.status?.dnsRoutes?.all ?? []) {
        TableColumn("Domain", value: \.domain)
        TableColumn("Profile", value: \.profileName)
        TableColumn("Source") { Text($0.source ?? "-") }
        TableColumn("State") { Text($0.state ?? "-") }
        TableColumn("") { route in
          if route.policy == "bound" {
            Button("Unbind") { store.unbindDNS(route) }
          }
        }
        .width(70)
      }
      BindForm(placeholder: "corp.example.com", profiles: store.status?.profiles ?? []) {
        store.bindDNS(profile: $0, domain: $1)
      }
    }
    .disabled(store.isBusy)
  }
}

private struct BindForm: View {
  let placeholder: String
  let profiles: [Profile]
  let onBind: (String, String) -> Void

  @State private var value = ""
  @State private var profileName = ""

  var body: some View {
    HStack {
      TextField(placeholder, text: $value)
      Picker("Profile", selection: $profileName) {
        ForEach(profiles) { Text($0.name).tag($0.name) }
      }
      .frame(width: 180)
      Button("Bind") {
        onBind(profileName, value.trimmingCharacters(in: .whitespaces))
        value = ""
      }
      .disabled(value.trimmingCharacters(in: .whitespaces).isEmpty || profileName.isEmpty)
    }
    .padding(8)
    .onAppear {
      if profileName.isEmpty {
        profileName = profiles.first?.name ?? ""
      }
    }
  }
}

private struct UpdatesPane: View {
  let store: TailmixStore

  var body: some View {
    Form {
      if let update = store.update {
        LabeledContent("Installed", value: update.currentVersion)
        LabeledContent("State", value: update.state)
        if let available = update.availableVersion {
          LabeledContent("Available", value: available)
        }
        if let checked = update.lastChecked {
          LabeledContent("Last checked") { Text(checked, style: .relative) + Text(" ago") }
        }
        Toggle("Automatic updates", isOn: Binding(get: { update.enabled }, set: store.setAutoUpdate))
        HStack {
          Button("Check now", action: store.checkForUpdate)
          Button("Install update", action: store.applyUpdate)
            .disabled(update.availableVersion == nil)
        }
      } else {
        ProgressView()
      }
    }
    .formStyle(.grouped)
    .disabled(store.isBusy)
  }
}

private struct ImportSession: Identifiable {
  let id = UUID()
  let backup: RulesBackup
  let plan: ImportPlan
}

private struct BackupPane: View {
  let store: TailmixStore

  @State private var errorMessage: String?
  @State private var session: ImportSession?

  var body: some View {
    Form {
      Section {
        Text("The rules file holds the accept-all settings of each profile, the IP and DNS bindings, and the search domains. Import adds and changes rules. It does not remove rules that are not in the file.")
          .foregroundStyle(.secondary)
        HStack {
          Button("Export…", action: exportRules)
          Button("Import…", action: importRules)
        }
        .disabled(store.status == nil)
      }
    }
    .formStyle(.grouped)
    .alert(
      "Backup",
      isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
      actions: { Button("OK") {} },
      message: { Text(errorMessage ?? "") }
    )
    .sheet(item: $session) { ImportSheet(store: store, session: $0) }
  }

  private func exportRules() {
    guard let status = store.status else {
      return
    }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "tailmix-rules-\(Date.now.formatted(.iso8601.year().month().day())).json"
    guard panel.runModal() == .OK, let url = panel.url else {
      return
    }
    do {
      let backup = RulesBackup(status: status, tailmixVersion: store.update?.currentVersion, now: .now)
      try backup.encoded().write(to: url, options: .atomic)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func importRules() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url, let status = store.status else {
      return
    }
    do {
      let backup = try RulesBackup.decode(Data(contentsOf: url))
      session = ImportSession(backup: backup, plan: ImportPlan(backup: backup, status: status))
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}

private struct ImportSheet: View {
  let store: TailmixStore
  let session: ImportSession

  @Environment(\.dismiss) private var dismiss
  @State private var plan: ImportPlan?
  @State private var message: String?
  @State private var isDone = false

  var body: some View {
    let plan = plan ?? session.plan
    VStack(alignment: .leading, spacing: 12) {
      Text("Import rules").font(.headline)
      List {
        if plan.changes.isEmpty {
          Text("All rules in the file are already set.")
        } else {
          Section("Changes") {
            ForEach(plan.changes, id: \.self) { Text($0.label) }
          }
        }
        if !plan.skipped.isEmpty {
          Section("Skipped") {
            ForEach(plan.skipped, id: \.self) { Text("\($0.rule): \($0.reason)").foregroundStyle(.secondary) }
          }
        }
      }
      if let message {
        Text(message).font(.callout)
      }
      if plan.changes.isEmpty || isDone {
        HStack {
          Spacer()
          Button("Close") { dismiss() }.keyboardShortcut(.defaultAction)
        }
      } else {
        HStack {
          LockBar(store: store)
          Spacer()
          Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
          Button("Apply") { Task { await apply(plan) } }
            .keyboardShortcut(.defaultAction)
            .disabled(store.unlockedUntil == nil || store.isBusy)
        }
      }
    }
    .padding()
    .frame(width: 520, height: 420)
  }

  private func apply(_ preview: ImportPlan) async {
    switch await store.apply(preview: preview, backup: session.backup) {
    case .busy:
      break
    case let .statusFailed(error):
      message = "Cannot read the tailmix status: \(error). Nothing was changed."
    case let .changed(next):
      plan = next
      message = "The rules changed. Check the list and click Apply again."
    case let .done(result):
      isDone = true
      if let error = result.error {
        message = "\(error) (\(result.applied) of \(result.total) changes applied). Import again to apply the rest."
      } else {
        message = "Applied \(result.applied) changes."
      }
    }
  }
}

private struct PrivacyPane: View {
  @AppStorage(Telemetry.enabledKey) private var isTelemetryEnabled = false
  @AppStorage(InstallID.key) private var installID: String?

  var body: some View {
    Form {
      Section {
        Toggle("Share crash reports", isOn: $isTelemetryEnabled)
        Text(Telemetry.reportContents)
          .foregroundStyle(.secondary)
      }
      if let installID {
        Section {
          LabeledContent("Install ID") {
            HStack {
              Text(installID).textSelection(.enabled).monospaced()
              Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(installID, forType: .string)
              }
            }
          }
          Text("To delete your reports, turn off sharing and email this ID to privacy@duckrubberduck.com.")
            .foregroundStyle(.secondary)
        }
      }
      Section {
        Link("Privacy Policy", destination: Telemetry.privacyPolicyURL)
      }
    }
    .formStyle(.grouped)
    .onChange(of: isTelemetryEnabled) { Telemetry.apply() }
  }
}

private struct AboutPane: View {
  let tailmixVersion: String?
  @Bindable var updater: AppUpdater

  private let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

  var body: some View {
    Form {
      Section {
        LabeledContent("App", value: "Tailmix UI \(appVersion)")
        LabeledContent("tailmix", value: tailmixVersion ?? "-")
      }
      Section {
        Button("Check for Updates…", action: updater.checkForUpdates)
          .disabled(!updater.canCheckForUpdates)
        Toggle("Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
          .disabled(!updater.canCheckForUpdates)
      }
      Section {
        LabeledContent("Created by", value: "Gus Fune")
        LabeledContent("Publisher", value: "Duck & Rubber Duck Ltd")
        LabeledContent("Copyright", value: "© 2026 Duck & Rubber Duck Ltd")
        LabeledContent("License") {
          Link("GNU AGPL v3.0", destination: URL(string: "https://www.gnu.org/licenses/agpl-3.0.html")!)
        }
      }
      Section {
        Text("Tailmix UI is not affiliated with tailmix or Tailscale.")
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }
}
