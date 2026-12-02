import SwiftUI
import DualSenseMacCore

struct TriggerEditorView: View {
    let title: String
    let accentColor: Color
    let liveValue: UInt8
    @Binding var config: TriggerConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                Text("Live: \(Int(Double(liveValue) / 255.0 * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // Live trigger pull bar + 10-zone resistance curve
            TriggerCurveVisualizer(
                curve: config.previewCurve(),
                livePosition: Double(liveValue) / 255.0,
                accent: accentColor
            )
            .frame(height: 68)

            Picker("Modus", selection: $config.mode) {
                ForEach(TriggerEffectMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.menu)

            Text(config.mode.shortDescription)
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            parameterControls
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var parameterControls: some View {
        switch config.mode {
        case .off:
            Text("Trigger verhält sich komplett neutral.")
                .font(.caption)
                .foregroundStyle(.secondary)

        case .feedback, .rigid:
            intSlider("Startposition (Zone)", value: $config.startPosition, range: 0...9)
            intSlider("Widerstand", value: $config.strength, range: 1...8)

        case .slopeFeedback:
            intSlider("Startzone", value: $config.startPosition, range: 0...8)
            intSlider("Endzone", value: $config.endPosition, range: max(config.startPosition + 1, 1)...9)
            intSlider("Start-Stärke", value: $config.strength, range: 1...8)
            intSlider("End-Stärke", value: $config.secondaryStrength, range: 1...8)

        case .weapon:
            intSlider("Wand-Start (Zone)", value: $config.startPosition, range: 2...7)
            intSlider("Druckpunkt / Break", value: $config.endPosition, range: max(config.startPosition + 1, 3)...8)
            intSlider("Abzugs-Härte", value: $config.strength, range: 1...8)

        case .vibration:
            intSlider("Startposition (Zone)", value: $config.startPosition, range: 0...9)
            intSlider("Vibrations-Stärke", value: $config.strength, range: 1...8)
            intSlider("Frequenz (Hz)", value: $config.frequency, range: 4...60)

        case .bow:
            intSlider("Startzone", value: $config.startPosition, range: 0...7)
            intSlider("Endzone", value: $config.endPosition, range: max(config.startPosition + 1, 1)...8)
            intSlider("Spannkraft", value: $config.strength, range: 1...8)
            intSlider("Rückzug / Snap", value: $config.secondaryStrength, range: 1...8)

        case .machine:
            intSlider("Startzone", value: $config.startPosition, range: 0...8)
            intSlider("Endzone", value: $config.endPosition, range: max(config.startPosition + 1, 1)...9)
            intSlider("Amplitude A", value: $config.strength, range: 1...8)
            intSlider("Amplitude B", value: $config.secondaryStrength, range: 1...8)
            intSlider("Frequenz (Hz)", value: $config.frequency, range: 4...60)
            intSlider("Periode", value: $config.period, range: 0...15)

        case .galloping:
            intSlider("Startzone", value: $config.startPosition, range: 0...8)
            intSlider("Endzone", value: $config.endPosition, range: max(config.startPosition + 1, 1)...9)
            intSlider("Impuls 1", value: $config.strength, range: 1...7)
            intSlider("Impuls 2", value: $config.secondaryStrength, range: max(config.strength + 1, 2)...8)
            intSlider("Frequenz (Hz)", value: $config.frequency, range: 4...45)

        case .customZones:
            VStack(alignment: .leading, spacing: 6) {
                Text("10 Zonen (0 = aus, 8 = max)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(0..<10, id: \.self) { idx in
                        VStack(spacing: 4) {
                            Text("\(config.customZones[safe: idx] ?? 0)")
                                .font(.caption2.monospacedDigit())
                            Slider(
                                value: Binding(
                                    get: { Double(config.customZones[safe: idx] ?? 0) },
                                    set: { newVal in
                                        if config.customZones.count < 10 {
                                            config.customZones = Array(repeating: 0, count: 10)
                                        }
                                        config.customZones[idx] = Int(newVal.rounded())
                                    }
                                ),
                                in: 0...8,
                                step: 1
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 24, height: 76)
                            Text("Z\(idx)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func intSlider(_ label: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                    .font(.caption)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(min(max(value.wrappedValue, range.lowerBound), range.upperBound)) },
                    set: { value.wrappedValue = Int($0.rounded()) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 1
            )
            .tint(accentColor)
        }
    }
}

struct TriggerCurveVisualizer: View {
    let curve: [Double]
    let livePosition: Double
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(0.06))

                // 10-zone bars
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<10, id: \.self) { idx in
                        let val = idx < curve.count ? curve[idx] : 0
                        RoundedRectangle(cornerRadius: 3)
                            .fill(accent.opacity(0.25 + val * 0.65))
                            .frame(height: max(4, (geo.size.height - 12) * val))
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

                // Live trigger position indicator line
                if livePosition > 0.01 {
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2.5, height: geo.size.height - 4)
                        .shadow(color: accent, radius: 4)
                        .offset(x: max(4, min(geo.size.width - 6, geo.size.width * livePosition)))
                }
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
