import Foundation

public enum RiveInputKind: String, Codable, Equatable {
    case number
    case boolean
    case trigger
    /// A view-model property that is not number, boolean, or trigger.
    case other
}

public struct RiveInputSpec: Equatable {
    public var name: String
    public var kind: RiveInputKind

    public init(name: String, kind: RiveInputKind) {
        self.name = name
        self.kind = kind
    }
}

public struct RiveViewModelSpec: Equatable {
    public var name: String
    public var properties: [RiveInputSpec]
    public var hasDefaultInstance: Bool

    public init(name: String, properties: [RiveInputSpec], hasDefaultInstance: Bool = true) {
        self.name = name
        self.properties = properties
        self.hasDefaultInstance = hasDefaultInstance
    }
}

public struct RiveMachineSpec: Equatable {
    public var artboardName: String
    public var stateMachineName: String
    public var inputs: [RiveInputSpec]
    /// View Model bound to this artboard. `nil` means the file has no data-binding controls.
    public var viewModel: RiveViewModelSpec?

    public init(
        artboardName: String,
        stateMachineName: String,
        inputs: [RiveInputSpec],
        viewModel: RiveViewModelSpec? = nil
    ) {
        self.artboardName = artboardName
        self.stateMachineName = stateMachineName
        self.inputs = inputs
        self.viewModel = viewModel
    }
}

public enum RiveContractIssue: Equatable, CustomStringConvertible {
    case missingArtboard(String)
    case missingStateMachine(String)
    case missingInput(String)
    case wrongType(name: String, expected: RiveInputKind, actual: RiveInputKind)
    case missingViewModel
    case unresolvedViewModel
    case missingViewModelInstance(String)
    case missingProperty(name: String, viewModel: String)
    case wrongPropertyType(name: String, expected: RiveInputKind, actual: RiveInputKind)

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
        case .missingViewModel:
            return "На артборде Sticker нет привязанной View Model."
        case .unresolvedViewModel:
            return "На артборде Sticker указана View Model, которой нет в файле."
        case .missingViewModelInstance(let name):
            return "У View Model «\(name)» нет экземпляра по умолчанию."
        case .missingProperty(let name, let viewModel):
            return "У View Model «\(viewModel)» нет свойства «\(name)»."
        case .wrongPropertyType(let name, let expected, let actual):
            return "Свойство «\(name)» имеет тип \(actual.rawValue), нужен \(expected.rawValue)."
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

    /// Passes when Sticker + Life exist and either the legacy inputs or the bound View Model match.
    /// Extra inputs, properties, and artboards are allowed. One complete mode is enough.
    public static func validate(_ machine: RiveMachineSpec) -> [RiveContractIssue] {
        let viewModels: [DiscoveredViewModel]
        let viewModelIndex: Int?
        if let viewModel = machine.viewModel {
            viewModelIndex = 0
            viewModels = [
                DiscoveredViewModel(
                    name: viewModel.name,
                    properties: viewModel.properties.map { DiscoveredInput(name: $0.name, kind: $0.kind) },
                    hasDefaultInstance: viewModel.hasDefaultInstance
                ),
            ]
        } else {
            viewModelIndex = nil
            viewModels = []
        }
        return validate(
            RivDescription(
                artboards: [
                    DiscoveredArtboard(
                        name: machine.artboardName,
                        viewModelIndex: viewModelIndex,
                        machines: [
                            DiscoveredMachine(
                                artboardName: machine.artboardName,
                                name: machine.stateMachineName,
                                inputs: machine.inputs.map { DiscoveredInput(name: $0.name, kind: $0.kind) }
                            ),
                        ]
                    ),
                ],
                viewModels: viewModels
            )
        )
    }

    /// A file passes when Sticker / Life match and at least one control mode is complete.
    public static func validate(_ description: RivDescription) -> [RiveContractIssue] {
        guard let sticker = description.artboards.first(where: { $0.name == artboardName }) else {
            return [.missingArtboard(artboardName), .missingStateMachine(stateMachineName)]
        }
        guard let life = sticker.machines.first(where: { $0.name == stateMachineName }) else {
            return [.missingStateMachine(stateMachineName)]
        }
        let legacy = legacyIssues(life.inputs)
        let bound = viewModelIssues(artboard: sticker, viewModels: description.viewModels)
        if legacy.isEmpty || bound.isEmpty {
            return []
        }
        return legacy + bound
    }

    /// Flat machine list from older callers. It has no View Model, so only legacy inputs can pass.
    public static func validate(machines: [DiscoveredMachine]) -> [RiveContractIssue] {
        var artboards: [DiscoveredArtboard] = []
        var indexByName: [String: Int] = [:]
        for machine in machines {
            let stored = DiscoveredMachine(
                artboardName: machine.artboardName,
                name: machine.name,
                inputs: machine.inputs
            )
            if let index = indexByName[machine.artboardName] {
                artboards[index].machines.append(stored)
            } else {
                indexByName[machine.artboardName] = artboards.count
                artboards.append(
                    DiscoveredArtboard(name: machine.artboardName, viewModelIndex: nil, machines: [stored])
                )
            }
        }
        return validate(RivDescription(artboards: artboards, viewModels: []))
    }

    private static func legacyIssues(_ inputs: [DiscoveredInput]) -> [RiveContractIssue] {
        var issues: [RiveContractIssue] = []
        for required in self.inputs {
            guard let found = inputs.first(where: { $0.name == required.name }) else {
                issues.append(.missingInput(required.name))
                continue
            }
            if found.kind != required.kind {
                issues.append(.wrongType(name: required.name, expected: required.kind, actual: found.kind))
            }
        }
        return issues
    }

    private static func viewModelIssues(
        artboard: DiscoveredArtboard,
        viewModels: [DiscoveredViewModel]
    ) -> [RiveContractIssue] {
        guard let index = artboard.viewModelIndex else {
            return [.missingViewModel]
        }
        guard viewModels.indices.contains(index) else {
            return [.unresolvedViewModel]
        }
        let viewModel = viewModels[index]
        var issues: [RiveContractIssue] = []
        if !viewModel.hasDefaultInstance {
            issues.append(.missingViewModelInstance(viewModel.name))
        }
        for required in inputs {
            guard let found = viewModel.properties.first(where: { $0.name == required.name }) else {
                issues.append(.missingProperty(name: required.name, viewModel: viewModel.name))
                continue
            }
            if found.kind != required.kind {
                issues.append(
                    .wrongPropertyType(name: required.name, expected: required.kind, actual: found.kind)
                )
            }
        }
        return issues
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

public struct DiscoveredArtboard: Equatable {
    public var name: String
    /// Index into `RivDescription.viewModels`. `nil` when the artboard has no bound View Model.
    /// Zero is a real index.
    public var viewModelIndex: Int?
    public var machines: [DiscoveredMachine]

    public init(name: String, viewModelIndex: Int?, machines: [DiscoveredMachine]) {
        self.name = name
        self.viewModelIndex = viewModelIndex
        self.machines = machines
    }
}

public struct DiscoveredViewModel: Equatable {
    public var name: String
    public var properties: [DiscoveredInput]
    /// True when a file-level instance (the runtime default is the first) exists for this View Model.
    public var hasDefaultInstance: Bool

    public init(name: String, properties: [DiscoveredInput], hasDefaultInstance: Bool) {
        self.name = name
        self.properties = properties
        self.hasDefaultInstance = hasDefaultInstance
    }
}

/// Artboards, state machines, legacy inputs, and View Models read from a `.riv` without the Apple runtime.
public struct RivDescription: Equatable {
    public var artboards: [DiscoveredArtboard]
    public var viewModels: [DiscoveredViewModel]

    public init(artboards: [DiscoveredArtboard], viewModels: [DiscoveredViewModel]) {
        self.artboards = artboards
        self.viewModels = viewModels
    }
}
