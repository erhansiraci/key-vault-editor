import SwiftUI

struct NewSecretSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var secretName = ""
    @State private var secretValue = ""
    @State private var isCreating = false
    @State private var errorMessage: String?

    private var isValid: Bool {
        !secretName.isEmpty && isValidSecretName(secretName)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("New Secret")
                    .font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()

            // Form
            Form {
                Section {
                    TextField("Secret Name", text: $secretName)
                        .textFieldStyle(.roundedBorder)

                    if !secretName.isEmpty && !isValidSecretName(secretName) {
                        Text("Name can only contain alphanumeric characters and hyphens")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text("Name")
                }

                Section {
                    TextEditor(text: $secretValue)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 150)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                        )
                } header: {
                    Text("Value")
                } footer: {
                    Text("The secret value can be plain text, JSON, or any string data")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = errorMessage {
                    Section {
                        Text(error)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            Divider()

            // Actions
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.escape)

                Spacer()

                Button {
                    createSecret()
                } label: {
                    if isCreating {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Create")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValid || isCreating)
                .keyboardShortcut(.return)
            }
            .padding()
        }
        .frame(width: 450, height: 400)
    }

    private func isValidSecretName(_ name: String) -> Bool {
        let pattern = "^[a-zA-Z0-9-]+$"
        return name.range(of: pattern, options: .regularExpression) != nil
    }

    private func createSecret() {
        isCreating = true
        errorMessage = nil

        Task {
            await appState.createSecret(name: secretName, value: secretValue)
            await MainActor.run {
                isCreating = false
                if appState.errorMessage == nil {
                    dismiss()
                } else {
                    errorMessage = appState.errorMessage
                }
            }
        }
    }
}
