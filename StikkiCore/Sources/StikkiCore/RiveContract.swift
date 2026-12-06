import Foundation

public enum RiveInputKind: String, Codable, Equatable {
    case number
    case boolean
    case trigger
}

public struct RiveInputSpec: Equatable {
    public var name: String
    public var kind: RiveInputKind

    public init(name: String, kind: RiveInputKind) {
        self.name = name
        self.kind = kind
    }
}

public struct RiveMachineSpec: Equatable {
    public var artboardName: String
    public var stateMachineName: String
    public var inputs: [RiveInputSpec]

    public init(artboardName: String, stateMachineName: String, inputs: [RiveInputSpec]) {
        self.artboardName = artboardName
        self.stateMachineName = stateMachineName
        self.inputs = inputs
    }
}

public enum RiveContractIssue: Equatable, CustomStringConvertible {
    case missingArtboard(String)
    case missingStateMachine(String)
    case missingInput(String)
    case wrongType(name: String, expected: RiveInputKind, actual: RiveInputKind)

    public var description: String {
        switch self {
        case .missingArtboard(let name):
            return "В файле нет артборда «\(name)»."
        case .missingStateMachine(let name):
            return "На артборде Sticker нет машины состояний «\(name)»."
        case .missingInput(let name):
            return "У машины Life нет входа «\(name)»."
        case .wrongType(let name, let expected, let actual):
            return "Вход «\(name)» имеет тип \(actual.rawValue), нужен \(expected.rawValue)."
        }
    }
}

public enum RiveStandard {
    public static let artboardName = "Sticker"
    public static let stateMachineName = "Life"
    public static let inputs: [RiveInputSpec] = [
        RiveInputSpec(name: "lookX", kind: .number),
        RiveInputSpec(name: "lookY", kind: .number),
        RiveInputSpec(name: "hover", kind: .boolean),
        RiveInputSpec(name: "click", kind: .trigger),
        RiveInputSpec(name: "mood", kind: .number),
    ]

    public static func validate(_ machine: RiveMachineSpec) -> [RiveContractIssue] {
        var issues: [RiveContractIssue] = []
        if machine.artboardName != artboardName {
            issues.append(.missingArtboard(artboardName))
        }
        if machine.stateMachineName != stateMachineName {
            issues.append(.missingStateMachine(stateMachineName))
        }
        for required in inputs {
            guard let found = machine.inputs.first(where: { $0.name == required.name }) else {
                issues.append(.missingInput(required.name))
                continue
            }
            if found.kind != required.kind {
                issues.append(.wrongType(name: required.name, expected: required.kind, actual: found.kind))
            }
        }
        return issues
    }

    /// A file passes when one discovered machine matches the standard. Extra inputs are allowed.
    public static func validate(machines: [DiscoveredMachine]) -> [RiveContractIssue] {
        let matches = machines.filter {
            $0.artboardName == artboardName && $0.name == stateMachineName
        }
        guard let machine = matches.first else {
            var issues: [RiveContractIssue] = []
            if !machines.contains(where: { $0.artboardName == artboardName }) {
                issues.append(.missingArtboard(artboardName))
            }
            issues.append(.missingStateMachine(stateMachineName))
            return issues
        }
        return validate(
            RiveMachineSpec(
                artboardName: machine.artboardName,
                stateMachineName: machine.name,
                inputs: machine.inputs.map { RiveInputSpec(name: $0.name, kind: $0.kind) }
            )
        )
    }
}

public struct DiscoveredInput: Equatable {
    public var name: String
    public var kind: RiveInputKind

    public init(name: String, kind: RiveInputKind) {
        self.name = name
        self.kind = kind
    }
}

public struct DiscoveredMachine: Equatable {
    public var artboardName: String
    public var name: String
    public var inputs: [DiscoveredInput]

    public init(artboardName: String, name: String, inputs: [DiscoveredInput]) {
        self.artboardName = artboardName
        self.name = name
        self.inputs = inputs
    }
}
