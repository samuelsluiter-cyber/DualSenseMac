import Foundation

/// Parses DualSenseX (DSX) / DualSenseY JSON UDP packets (default port 6969)
/// so Windows game mods running inside Wine/Whisky can dynamically drive triggers & LEDs on macOS!
public enum DSXUDPAction: Equatable, Sendable {
    case setLeftTrigger(TriggerConfig)
    case setRightTrigger(TriggerConfig)
    case setLightbar(RGBColor)
    case setPlayerLEDs(UInt8)
    case setMicLED(UInt8)
    case resetToUserSettings
}

public enum DSXUDPParser {

    /// Flexible JSON value wrapper for DSX mixed int/string parameter arrays
    private enum JSONValue: Decodable {
        case int(Int)
        case double(Double)
        case string(String)
        case bool(Bool)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let v = try? container.decode(Int.self) {
                self = .int(v)
            } else if let v = try? container.decode(Double.self) {
                self = .double(v)
            } else if let v = try? container.decode(Bool.self) {
                self = .bool(v)
            } else if let v = try? container.decode(String.self) {
                self = .string(v)
            } else {
                self = .int(0)
            }
        }

        var intValue: Int? {
            switch self {
            case .int(let v): return v
            case .double(let v): return Int(v.rounded())
            case .string(let s): return Int(s)
            case .bool(let b): return b ? 1 : 0
            }
        }

        var stringValue: String {
            switch self {
            case .int(let v): return String(v)
            case .double(let v): return String(v)
            case .string(let s): return s
            case .bool(let b): return b ? "true" : "false"
            }
        }
    }

    private struct RawInstruction: Decodable {
        let type: JSONValue
        let parameters: [JSONValue]?
    }

    private struct RawPacket: Decodable {
        let instructions: [RawInstruction]?
    }

    public static func parse(data: Data) -> [DSXUDPAction] {
        guard let packet = try? JSONDecoder().decode(RawPacket.self, from: data),
              let instructions = packet.instructions else {
            return []
        }

        var actions: [DSXUDPAction] = []

        for instr in instructions {
            let params = instr.parameters ?? []
            let typeInt = instr.type.intValue
            let typeStr = instr.type.stringValue.lowercased()

            // InstructionType 1 = TriggerUpdate
            if typeInt == 1 || typeStr == "triggerupdate" {
                guard params.count >= 3 else { continue }
                // params[0] = controllerIndex, params[1] = trigger (1=Left, 2=Right), params[2] = mode
                let triggerIndex = params[1].intValue ?? 0
                let triggerConfig = parseTriggerMode(params: Array(params.dropFirst(2)))
                if triggerIndex == 1 {
                    actions.append(.setLeftTrigger(triggerConfig))
                } else if triggerIndex == 2 {
                    actions.append(.setRightTrigger(triggerConfig))
                }
            }
            // InstructionType 2 = RGBUpdate -> [controllerIndex, r, g, b]
            else if typeInt == 2 || typeStr == "rgbupdate" {
                guard params.count >= 4,
                      let r = params[1].intValue,
                      let g = params[2].intValue,
                      let b = params[3].intValue else { continue }
                actions.append(.setLightbar(RGBColor(
                    red: UInt8(clamping: r),
                    green: UInt8(clamping: g),
                    blue: UInt8(clamping: b)
                )))
            }
            // InstructionType 3 = PlayerLED -> [controllerIndex, led1..led5]
            else if typeInt == 3 || typeStr == "playerled" {
                if params.count >= 6 {
                    var mask: UInt8 = 0
                    for i in 0..<5 {
                        if (params[1 + i].intValue ?? 0) != 0 {
                            mask |= UInt8(1 << i)
                        }
                    }
                    actions.append(.setPlayerLEDs(mask))
                } else if params.count >= 2, let count = params[1].intValue {
                    let presets: [UInt8] = [0x00, 0x04, 0x0A, 0x15, 0x1B, 0x1F]
                    actions.append(.setPlayerLEDs(presets[min(max(count, 0), 5)]))
                }
            }
            // InstructionType 5 = MicLED -> [controllerIndex, mode (0=On, 1=Pulse, 2=Off in DSX)]
            else if typeInt == 5 || typeStr == "micled" {
                if params.count >= 2, let m = params[1].intValue {
                    // DSX enum: 0=On, 1=Pulse, 2=Off -> DualSense HW: 0=Off, 1=On, 2=Pulse
                    let hwMode: UInt8 = (m == 0) ? 1 : ((m == 1) ? 2 : 0)
                    actions.append(.setMicLED(hwMode))
                }
            }
            // InstructionType 7 = ResetToUserSettings
            else if typeInt == 7 || typeStr == "resettousersettings" {
                actions.append(.resetToUserSettings)
            }
        }

        return actions
    }

    private static func parseTriggerMode(params: [JSONValue]) -> TriggerConfig {
        guard let first = params.first else { return .off }
        let modeInt = first.intValue
        let modeStr = first.stringValue.lowercased()
        let extra = params.dropFirst().compactMap { $0.intValue }

        // DSX TriggerMode enum:
        // 0=Normal, 1=GameCube, 2=VerySoft, 3=Soft, 4=Hard, 5=VeryHard, 6=Hardest,
        // 7=Rigid, 8=VibrateTrigger, 9=Choppy, 10=Medium, 11=VibrateTriggerPulse,
        // 12=CustomTriggerValue, 13=Resistance, 14=Bow, 15=Galloping,
        // 16=SemiAutomaticGun, 17=AutomaticGun, 18=Machine
        if modeInt == 0 || modeStr == "normal" || modeStr == "off" {
            return .off
        }
        if modeInt == 1 || modeStr == "gamecube" {
            return TriggerConfig(mode: .weapon, startPosition: 4, endPosition: 7, strength: 8)
        }
        if modeInt == 2 || modeStr == "verysoft" {
            return TriggerConfig(mode: .feedback, startPosition: 1, strength: 1)
        }
        if modeInt == 3 || modeStr == "soft" {
            return TriggerConfig(mode: .feedback, startPosition: 1, strength: 2)
        }
        if modeInt == 10 || modeStr == "medium" {
            return TriggerConfig(mode: .feedback, startPosition: 1, strength: 4)
        }
        if modeInt == 4 || modeStr == "hard" {
            return TriggerConfig(mode: .feedback, startPosition: 1, strength: 6)
        }
        if modeInt == 5 || modeStr == "veryhard" {
            return TriggerConfig(mode: .feedback, startPosition: 1, strength: 7)
        }
        if modeInt == 6 || modeStr == "hardest" {
            return TriggerConfig(mode: .feedback, startPosition: 0, strength: 8)
        }
        if modeInt == 7 || modeStr == "rigid" {
            return TriggerConfig(mode: .rigid, startPosition: 0, strength: 8)
        }
        if modeInt == 8 || modeInt == 11 || modeStr == "vibratetrigger" || modeStr == "vibratetriggerpulse" {
            let freq = extra.first ?? 18
            return TriggerConfig(mode: .vibration, startPosition: 1, strength: 6, frequency: freq)
        }
        if modeInt == 9 || modeStr == "choppy" {
            return TriggerConfig(mode: .customZones, customZones: [0, 6, 0, 6, 0, 6, 0, 6, 0, 6])
        }
        if modeInt == 13 || modeStr == "resistance" {
            let start = extra.count > 0 ? extra[0] : 0
            let force = extra.count > 1 ? extra[1] : 5
            return TriggerConfig(mode: .feedback, startPosition: start, strength: max(force, 1))
        }
        if modeInt == 14 || modeStr == "bow" {
            let start = extra.count > 0 ? extra[0] : 1
            let end = extra.count > 1 ? extra[1] : 6
            let force = extra.count > 2 ? extra[2] : 5
            let snap = extra.count > 3 ? extra[3] : 6
            return TriggerConfig(mode: .bow, startPosition: start, endPosition: end, strength: force, secondaryStrength: snap)
        }
        if modeInt == 15 || modeStr == "galloping" {
            let start = extra.count > 0 ? extra[0] : 1
            let end = extra.count > 1 ? extra[1] : 8
            let firstFoot = extra.count > 2 ? extra[2] : 2
            let secondFoot = extra.count > 3 ? extra[3] : 5
            let freq = extra.count > 4 ? extra[4] : 15
            return TriggerConfig(mode: .galloping, startPosition: start, endPosition: end, strength: firstFoot + 1, secondaryStrength: secondFoot + 1, frequency: freq)
        }
        if modeInt == 16 || modeStr == "semiautomaticgun" || modeStr == "weapon" {
            let start = extra.count > 0 ? extra[0] : 2
            let end = extra.count > 1 ? extra[1] : 6
            let force = extra.count > 2 ? extra[2] : 7
            return TriggerConfig(mode: .weapon, startPosition: start, endPosition: end, strength: force)
        }
        if modeInt == 17 || modeStr == "automaticgun" || modeStr == "vibration" {
            let start = extra.count > 0 ? extra[0] : 1
            let strength = extra.count > 1 ? extra[1] : 6
            let freq = extra.count > 2 ? extra[2] : 22
            return TriggerConfig(mode: .vibration, startPosition: start, strength: strength, frequency: freq)
        }
        if modeInt == 18 || modeStr == "machine" {
            let start = extra.count > 0 ? extra[0] : 1
            let end = extra.count > 1 ? extra[1] : 8
            let ampA = extra.count > 2 ? extra[2] : 5
            let ampB = extra.count > 3 ? extra[3] : 7
            let freq = extra.count > 4 ? extra[4] : 25
            let period = extra.count > 5 ? extra[5] : 2
            return TriggerConfig(mode: .machine, startPosition: start, endPosition: end, strength: ampA + 1, secondaryStrength: ampB + 1, frequency: freq, period: period)
        }

        return .off
    }
}
