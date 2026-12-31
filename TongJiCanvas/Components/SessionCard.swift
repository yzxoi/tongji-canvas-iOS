import SwiftUI

// MARK: - SessionCard (Material 3 Expressive segmented row with consistent geometry)

struct SessionCard: View {
    let session: UserSession
    @Binding var isSelected: Bool
    var index: Int = 0
    var total: Int = 1
    var isEditing: Bool = false
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.m3) private var m3

    private var initial: String {
        session.displayName.first.map { String($0).uppercased() } ?? "?"
    }

    private var rowShape: UnevenRoundedRectangle {
        M3SegmentedShape.shape(index: index, total: total)
    }

    var body: some View {
        let active = isSelected && !isEditing

        HStack(spacing: 14) {
            Button {
                if isEditing {
                    onEdit()
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                        isSelected.toggle()
                    }
                }
            } label: {
                HStack(spacing: 14) {
                    avatarBadge(active: active)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.displayName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(active ? m3.onPrimaryContainer : m3.onSurface)
                            .lineLimit(1)

                        if !session.hasCredentials {
                            Text("Needs sign-in")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(m3.warning)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(m3.warningContainer, in: Capsule())
                        }
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isEditing {
                HStack(spacing: 8) {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(m3.onSurface)
                            .frame(width: 34, height: 34)
                            .background(m3.surfaceContainerHigh, in: Circle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Edit \(session.displayName)")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(m3.error)
                            .frame(width: 34, height: 34)
                            .background(m3.errorContainer, in: Circle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Delete \(session.displayName)")
                }
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(active ? m3.primaryContainer : m3.surfaceContainer, in: rowShape)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: active)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: isEditing)
        .sensoryFeedback(.selection, trigger: isSelected)
        .contextMenu {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                    isSelected.toggle()
                }
            } label: {
                Label(isSelected ? "Deselect" : "Select", systemImage: isSelected ? "circle" : "checkmark.circle")
            }
            Button(action: onEdit) {
                Label("Edit", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func avatarBadge(active: Bool) -> some View {
        ZStack {
            Circle()
                .fill(active ? m3.primary : m3.surfaceContainerHigh)
                .frame(width: 40, height: 40)

            if active {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(m3.onPrimary)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Text(initial)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(m3.onPrimaryContainer)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
    }
}
