import JournalKit
import SwiftUI
import UniformTypeIdentifiers

struct BackupFile: FileDocument {
  static var readableContentTypes: [UTType] { [.data] }
  let data: Data
  init(data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else {
      throw CocoaError(.fileReadCorruptFile)
    }
    self.data = data
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}

struct SettingsView: View {
  @Environment(Store.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var password = ""
  @State private var repeated = ""
  @State private var file: BackupFile?
  @State private var exporting = false
  @State private var importing = false
  @State private var restored: Journal?
  @State private var message: String?
  @State private var backupDate: Date?

  var body: some View {
    Form {
      Section {
        if let date = store.data.lastBackup {
          LabeledContent("Last export", value: date.formatted(date: .abbreviated, time: .shortened))
        }
        SecureField("Backup password", text: $password)
        SecureField("Repeat for export", text: $repeated)
        Button("Export backup") {
          do {
            backupDate = Date()
            file = BackupFile(data: try Vault.seal(store.data, password: password))
            exporting = true
          } catch { message = "Unable to create backup." }
        }.disabled(password.count < 8 || repeated != password)
        Button("Open backup") { importing = true }.disabled(password.isEmpty)
      } header: {
        Text("Encrypted backup")
      } footer: {
        Text(
          "Use at least eight characters. Keep the password safe and copy the exported file to your Mac. To restore, enter the password once and open the file. Apple Health measurements are read again with permission."
        )
      }
      if let message { Text(message).foregroundStyle(.secondary) }
      Section("Food data") {
        Text("USDA FoodData Central · FNDDS 2021–2023")
        Link(
          "Open Food Facts · ODbL", destination: URL(string: "https://world.openfoodfacts.org/")!)
      }
    }
    .navigationTitle("Settings")
    .toolbar { Button("Done") { dismiss() } }
    .fileExporter(
      isPresented: $exporting, document: file, contentType: .data,
      defaultFilename: "LiftLog-\(Date().formatted(.iso8601.year().month().day())).liftlog"
    ) { result in
      switch result {
      case .success:
        store.update { $0.lastBackup = backupDate }
        message = "Backup exported."
      case .failure: message = "Export failed."
      }
      file = nil
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
      do {
        let url = try result.get()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        restored = try Vault.unseal(data, password: password)
      } catch { message = "Unable to open backup. Check the password and file." }
    }
    .confirmationDialog(
      "Replace your current journal?",
      isPresented: Binding(
        get: { restored != nil }, set: { if !$0 { restored = nil } }
      ), titleVisibility: .visible
    ) {
      Button("Restore backup", role: .destructive) {
        guard let restored else { return }
        if store.update({ $0 = restored }) {
          if restored.health { store.importWeights() }
          store.revision += 1
          dismiss()
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        "Backup from \(restored?.lastBackup?.formatted() ?? "unknown date"). Newer entries will be replaced. Export your current journal first if you need them."
      )
    }
  }
}
