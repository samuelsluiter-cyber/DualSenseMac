import SwiftUI
import DualSenseMacCore

struct TriggerEditorView: View {
    let title: String
    var button: ControllerButton? = nil
    let accentColor: Color
    let liveValue: UInt8
    @Binding var config: TriggerConfig

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let button {
                    ButtonGlyph(button: button, size: .compact)
                }
                Text(title)
                    .font(.headline)
                Spacer()
                Text(L10n.t(
                    en: "Live: \(Int(Double(liveValue) / 255.0 * 100))%",
                    de: "Live: \(Int(Double(liveValue) / 255.0 * 100))%",
                    fr: "En direct : \(Int(Double(liveValue) / 255.0 * 100)) %"
                ))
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

            Picker(L10n.t(en: "Mode", de: "Modus", fr: "Mode"), selection: Binding(
                get: { config.mode },
                set: { newMode in
                    var updated = config
                    updated.mode = newMode
                    updated.clampParametersForMode()
                    config = updated
                }
            )) {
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
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark
                      ? Color.white.opacity(0.05)
                      : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private var parameterControls: some View {
        switch config.mode {
        case .off:
            Text(L10n.t(
                en: "Trigger behaves completely neutrally.",
                de: "Trigger verhält sich komplett neutral.",
                fr: "La gâchette reste totalement neutre."
            ))
                .font(.caption)
                .foregroundStyle(.secondary)

        case .feedback, .rigid:
            intSlider(L10n.t(en: "Start Position (Zone)", de: "Startposition (Zone)", fr: "Position de départ (zone)"), value: $config.startPosition, range: 0...9)
            intSlider(L10n.t(en: "Resistance", de: "Widerstand", fr: "Résistance"), value: $config.strength, range: 1...8)

        case .slopeFeedback:
            intSlider(L10n.t(en: "Start Zone", de: "Startzone", fr: "Zone de départ"), value: clampedStartBinding, range: config.validStartPositionRange)
            intSlider(L10n.t(en: "End Zone", de: "Endzone", fr: "Zone de fin"), value: $config.endPosition, range: config.validEndPositionRange)
            intSlider(L10n.t(en: "Start Strength", de: "Start-Stärke", fr: "Force initiale"), value: $config.strength, range: config.validStrengthRange)
            intSlider(L10n.t(en: "End Strength", de: "End-Stärke", fr: "Force finale"), value: $config.secondaryStrength, range: config.validSecondaryStrengthRange)

        case .weapon:
            intSlider(L10n.t(en: "Wall Start (Zone)", de: "Wand-Start (Zone)", fr: "Début du mur (zone)"), value: clampedStartBinding, range: config.validStartPositionRange)
            intSlider(L10n.t(en: "Breakpoint", de: "Druckpunkt / Break", fr: "Point de rupture"), value: $config.endPosition, range: config.validEndPositionRange)
            intSlider(L10n.t(en: "Trigger Weight", de: "Abzugs-Härte", fr: "Dureté de détente"), value: $config.strength, range: config.validStrengthRange)

        case .vibration:
            intSlider(L10n.t(en: "Start Position (Zone)", de: "Startposition (Zone)", fr: "Position de départ (zone)"), value: $config.startPosition, range: config.validStartPositionRange)
            intSlider(L10n.t(en: "Vibration Strength", de: "Vibrations-Stärke", fr: "Intensité de vibration"), value: $config.strength, range: config.validStrengthRange)
            intSlider(L10n.t(en: "Frequency (Hz)", de: "Frequenz (Hz)", fr: "Fréquence (Hz)"), value: $config.frequency, range: 4...60)

        case .bow:
            intSlider(L10n.t(en: "Start Zone", de: "Startzone", fr: "Zone de départ"), value: clampedStartBinding, range: config.validStartPositionRange)
            intSlider(L10n.t(en: "End Zone", de: "Endzone", fr: "Zone de fin"), value: $config.endPosition, range: config.validEndPositionRange)
            intSlider(L10n.t(en: "Draw Force", de: "Spannkraft", fr: "Tension"), value: $config.strength, range: config.validStrengthRange)
            intSlider(L10n.t(en: "Snap-Back", de: "Rückzug / Snap", fr: "Relâchement"), value: $config.secondaryStrength, range: config.validSecondaryStrengthRange)

        case .machine:
            intSlider(L10n.t(en: "Start Zone", de: "Startzone", fr: "Zone de départ"), value: clampedStartBinding, range: config.validStartPositionRange)
            intSlider(L10n.t(en: "End Zone", de: "Endzone", fr: "Zone de fin"), value: $config.endPosition, range: config.validEndPositionRange)
            intSlider(L10n.t(en: "Amplitude A", de: "Amplitude A", fr: "Amplitude A"), value: $config.strength, range: config.validStrengthRange)
            intSlider(L10n.t(en: "Amplitude B", de: "Amplitude B", fr: "Amplitude B"), value: $config.secondaryStrength, range: config.validSecondaryStrengthRange)
            intSlider(L10n.t(en: "Frequency (Hz)", de: "Frequenz (Hz)", fr: "Fréquence (Hz)"), value: $config.frequency, range: 4...60)
            intSlider(L10n.t(en: "Period", de: "Periode", fr: "Période"), value: $config.period, range: 0...15)

        case .galloping:
            intSlider(L10n.t(en: "Start Zone", de: "Startzone", fr: "Zone de départ"), value: clampedStartBinding, range: config.validStartPositionRange)
            intSlider(L10n.t(en: "End Zone", de: "Endzone", fr: "Zone de fin"), value: $config.endPosition, range: config.validEndPositionRange)
            intSlider(L10n.t(en: "Pulse 1", de: "Impuls 1", fr: "Impulsion 1"), value: clampedStrengthBinding, range: config.validStrengthRange)
            intSlider(L10n.t(en: "Pulse 2", de: "Impuls 2", fr: "Impulsion 2"), value: $config.secondaryStrength, range: config.validSecondaryStrengthRange)
            intSlider(L10n.t(en: "Frequency (Hz)", de: "Frequenz (Hz)", fr: "Fréquence (Hz)"), value: $config.frequency, range: 4...45)

        case .customZones:
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t(
                    en: "10 zones (0 = off, 8 = max)",
                    de: "10 Zonen (0 = aus, 8 = max)",
                    fr: "10 zones (0 = désactivé, 8 = max)"
                ))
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

    private var clampedStartBinding: Binding<Int> {
        Binding(
            get: { config.startPosition },
            set: { newVal in
                var updated = config
                updated.startPosition = newVal
                updated.clampParametersForMode()
                config = updated
            }
        )
    }

    private var clampedStrengthBinding: Binding<Int> {
        Binding(
            get: { config.strength },
            set: { newVal in
                var updated = config
                updated.strength = newVal
                updated.clampParametersForMode()
                config = updated
            }
        )
    }

    private func intSlider(_ label: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        let lower = min(range.lowerBound, range.upperBound)
        let upper = max(range.lowerBound, range.upperBound)
        let safeRange = lower...upper
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                    .font(.caption)
                Spacer()
                Text("\(min(max(value.wrappedValue, safeRange.lowerBound), safeRange.upperBound))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if safeRange.lowerBound < safeRange.upperBound {
                Slider(
                    value: Binding(
                        get: { Double(min(max(value.wrappedValue, safeRange.lowerBound), safeRange.upperBound)) },
                        set: { value.wrappedValue = Int($0.rounded()) }
                    ),
                    in: Double(safeRange.lowerBound)...Double(safeRange.upperBound),
                    step: 1
                )
                .tint(accentColor)
            }
        }
    }
}

struct TriggerCurveVisualizer: View {
    let curve: [Double]
    let livePosition: Double
    let accent: Color

    @Environment(\.colorScheme) private var colorScheme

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
                        .fill(colorScheme == .dark ? Color.white : accent)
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
