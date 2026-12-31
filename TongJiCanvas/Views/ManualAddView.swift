import SwiftUI

struct ManualAddView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.m3) private var m3
    @EnvironmentObject var repo: SessionRepository

    @State private var displayName = ""
    @State private var accessToken = ""
    @State private var saveFailed = false

    private var trimmedName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Display Name") {
                    TextField("Name or Student ID", text: $displayName)
                        .listRowBackground(m3.surfaceContainer)
                }

                Section {
                    TextEditor(text: $accessToken)
                        .font(.footnote.monospaced())
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 110)
                        .overlay(alignment: .topLeading) {
                            if accessToken.isEmpty {
                                Text("_canvas_middle_session=...")
                                    .font(.footnote.monospaced())
                                    .foregroundStyle(m3.onSurfaceVariant.opacity(0.6))
                                    .padding(.top, 8)
                                    .padding(.leading, 4)
                                    .allowsHitTesting(false)
                            }
                        }
                        .listRowBackground(m3.surfaceContainer)
                } header: {
                    Text("Credential Cookie")
                } footer: {
                    Text("Stored securely in the device Keychain.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("Paste Credential")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Keychain could not save the credential.", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard !trimmedName.isEmpty else { return }
                        do {
                            try repo.addOrUpdate(
                                displayName: trimmedName,
                                accessToken: accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : accessToken
                            )
                            dismiss()
                        } catch {
                            saveFailed = true
                        }
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
    }
}
