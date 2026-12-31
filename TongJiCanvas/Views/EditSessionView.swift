import SwiftUI

struct EditSessionView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.m3) private var m3
    @EnvironmentObject var repo: SessionRepository

    let session: UserSession
    @State private var displayName: String
    @State private var accessToken: String
    @State private var selectedGroupIds: Set<UUID>
    @State private var saveFailed = false

    init(session: UserSession) {
        self.session = session
        _displayName = State(initialValue: session.displayName)
        _accessToken = State(initialValue: session.accessToken ?? "")
        _selectedGroupIds = State(initialValue: [])
    }

    private var trimmedName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Display Name") {
                    TextField("Display Name", text: $displayName)
                        .listRowBackground(m3.surfaceContainer)
                }

                Section("Credential Cookie") {
                    TextEditor(text: $accessToken)
                        .font(.footnote.monospaced())
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 110)
                        .listRowBackground(m3.surfaceContainer)
                }

                if !repo.courses.isEmpty {
                    Section("Groups") {
                        ForEach(repo.courses) { course in
                            Toggle(course.name, isOn: Binding(
                                get: { selectedGroupIds.contains(course.id) },
                                set: { if $0 { selectedGroupIds.insert(course.id) } else { selectedGroupIds.remove(course.id) } }
                            ))
                            .tint(m3.primary)
                            .listRowBackground(m3.surfaceContainer)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("Edit Identity")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Keychain could not save the credential.", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard !trimmedName.isEmpty else { return }
                        var updated = session
                        updated.displayName = trimmedName
                        updated.accessToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : accessToken
                        do {
                            try repo.update(updated)
                        } catch {
                            saveFailed = true
                            return
                        }
                        for i in repo.courses.indices {
                            let cid = repo.courses[i].id
                            var course = repo.courses[i]
                            if selectedGroupIds.contains(cid) {
                                if !course.memberIds.contains(session.id) { course.memberIds.append(session.id) }
                            } else {
                                course.memberIds.removeAll { $0 == session.id }
                            }
                            repo.update(course)
                        }
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear {
                selectedGroupIds = Set(repo.courses.filter { $0.memberIds.contains(session.id) }.map(\.id))
            }
        }
    }
}
