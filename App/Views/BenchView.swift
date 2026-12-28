import SwiftUI

/// Runs the bundled clips through the downloaded models and shows text and time.
struct BenchView: View {
    @EnvironmentObject private var engines: EngineManager
    @StateObject private var runner = BenchRunner()

    var body: some View {
        List {
            Section {
                Button(runner.isRunning ? runner.note : UIStrings.text("ui_run_on_downloaded_models")) {
                    let ids = EngineID.allCases.filter { engines.state($0).isUsable }
                    Task { await runner.run(engines: ids, languages: [SharedSettings.languageMode]) }
                }
                .disabled(runner.isRunning)
            } footer: {
                Text(UIStrings.text("ui_test_speed_with_six_audio_clips_in"))
            }

            ForEach(runner.rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(EngineID(rawValue: row.engine)?.title ?? row.engine) · \(row.clip)")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(String(format: "%.2f s", row.processSeconds))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Text(row.error ?? row.text)
                        .font(.footnote)
                        .foregroundStyle(row.error == nil ? Color.primary : Color.red)
                    Text(String(format: UIStrings.text("ui_character_error_rate") + " %.0f%%", row.cer * 100))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .gardenList()
        .navigationTitle(UIStrings.text("ui_model_check"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
