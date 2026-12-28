import SwiftUI

struct ModelsView: View {
    @EnvironmentObject private var engines: EngineManager

    var body: some View {
        List {
            ForEach(EngineID.allCases) { id in
                Section {
                    ModelRow(id: id)
                }
            }
        }
        .gardenList()
        .navigationTitle(UIStrings.text("ui_speech_model"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await engines.refresh() }
    }
}

private struct ModelRow: View {
    @EnvironmentObject private var engines: EngineManager
    let id: EngineID

    var body: some View {
        let state = engines.state(id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(id.title)
                    .font(.headline)
                if id.isExperimental {
                    Text(UIStrings.text("ui_experimental"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text(id.sizeLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Text(id.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            switch state {
            case .notDownloaded:
                Button(UIStrings.text("ui_download")) { Task { await engines.download(id) } }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("download-\(id.rawValue)")
            case .downloading(let fraction):
                ProgressView(value: fraction) {
                    Text(UIStrings.text("ui_downloading") + " \(Int(fraction * 100))%")
                        .font(.footnote)
                        .monospacedDigit()
                }
            case .failed(let message):
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
                Button(UIStrings.text("ui_try_again")) { Task { await engines.download(id) } }
                    .buttonStyle(.bordered)
            case .downloaded, .loading, .ready:
                HStack {
                    if engines.selected == id {
                        Label(state == .loading ? UIStrings.text("ui_loading") : UIStrings.text("ui_in_use"), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.subheadline.weight(.medium))
                    } else {
                        Button(UIStrings.text("ui_use")) { engines.selected = id }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("use-\(id.rawValue)")
                    }
                    Spacer()
                    if id != .apple {
                        Button(UIStrings.text("ui_delete"), role: .destructive) { Task { await engines.delete(id) } }
                            .buttonStyle(.borderless)
                            .font(.subheadline)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
