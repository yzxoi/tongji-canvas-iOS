import SwiftUI

struct AddCourseView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.m3) private var m3
    @EnvironmentObject var repo: SessionRepository

    @State private var courseName = ""
    @State private var selectedMemberIds: Set<UUID> = []

    private var trimmedName: String {
        courseName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Group Name") {
                    TextField("e.g. Calculus A", text: $courseName)
                        .listRowBackground(m3.surfaceContainer)
                }

                if !repo.sessions.isEmpty {
                    Section("Members") {
                        ForEach(repo.sessions) { s in
                            Toggle(isOn: Binding(
                                get: { selectedMemberIds.contains(s.id) },
                                set: { if $0 { selectedMemberIds.insert(s.id) } else { selectedMemberIds.remove(s.id) } }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.displayName)
                                        .foregroundStyle(m3.onSurface)
                                    if !s.hasCredentials {
                                        Text("Needs sign-in")
                                            .font(.caption)
                                            .foregroundStyle(m3.warning)
                                    }
                                }
                            }
                            .tint(m3.primary)
                            .listRowBackground(m3.surfaceContainer)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("New Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        guard !trimmedName.isEmpty else { return }
                        var c = repo.addCourse(name: trimmedName)
                        c.memberIds = Array(selectedMemberIds)
                        repo.update(c)
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
    }
}
