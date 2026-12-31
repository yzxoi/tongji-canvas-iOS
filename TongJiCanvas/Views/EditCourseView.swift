import SwiftUI

struct EditCourseView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.m3) private var m3
    @EnvironmentObject var repo: SessionRepository

    let course: Course
    @State private var courseName: String
    @State private var memberIds: Set<UUID>

    init(course: Course) {
        self.course = course
        _courseName = State(initialValue: course.name)
        _memberIds  = State(initialValue: Set(course.memberIds))
    }

    private var trimmedName: String {
        courseName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Group Name") {
                    TextField("Group Name", text: $courseName)
                        .listRowBackground(m3.surfaceContainer)
                }

                Section("Members") {
                    if repo.sessions.isEmpty {
                        Text("No identities yet")
                            .foregroundStyle(m3.onSurfaceVariant)
                            .listRowBackground(m3.surfaceContainer)
                    } else {
                        ForEach(repo.sessions) { s in
                            Toggle(isOn: Binding(
                                get: { memberIds.contains(s.id) },
                                set: { if $0 { memberIds.insert(s.id) } else { memberIds.remove(s.id) } }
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

                Section {
                    Button("Delete Group", role: .destructive) {
                        repo.remove(courseId: course.id)
                        dismiss()
                    }
                    .listRowBackground(m3.surfaceContainer)
                }
            }
            .scrollContentBackground(.hidden)
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("Edit Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard !trimmedName.isEmpty else { return }
                        var updated = course
                        updated.name = trimmedName
                        updated.memberIds = Array(memberIds)
                        repo.update(updated)
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
    }
}
