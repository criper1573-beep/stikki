import Foundation

public enum RivReadError: Error, Equatable {
    case truncated
    case badHeader
    case unsupportedMajor(Int)
    case unknownProperty(UInt16)
    case valueTooLarge
}

/// Reads artboard names, state-machine names, classic inputs, and View Model properties out of a `.riv`.
/// Enough to reject a file that does not follow the character standard before the Apple runtime loads it.
public enum RivCatalog {
    public static func machines(in data: Data) throws -> [DiscoveredMachine] {
        try describe(data).artboards.flatMap(\.machines)
    }

    public static func describe(_ data: Data) throws -> RivDescription {
        var reader = Reader(data: data)
        let header = try reader.readHeader()
        guard header.major == 7 else { throw RivReadError.unsupportedMajor(header.major) }

        let artboard = 1
        let stateMachine = 53
        let numberInput = 56
        let triggerInput = 58
        let boolInput = 59
        let viewModel = 435
        let viewModelInstance = 437
        let componentName = UInt16(4)
        let animationName = UInt16(55)
        let inputName = UInt16(138)
        let propertyName = UInt16(557)
        let artboardViewModelId = UInt16(583)
        let instanceViewModelId = UInt16(566)

        var artboardName = ""
        var artboards: [DiscoveredArtboard] = []
        var open: DiscoveredMachine?
        var viewModels: [DiscoveredViewModel] = []
        var sawArtboard = false

        func closeMachine() {
            guard let machine = open else { return }
            if artboards.isEmpty {
                artboards.append(
                    DiscoveredArtboard(name: machine.artboardName, viewModelIndex: nil, machines: [machine])
                )
            } else {
                artboards[artboards.count - 1].machines.append(machine)
            }
            open = nil
        }

        while reader.hasMore {
            let object = try reader.readObject(toc: header.toc)
            switch object.type {
            case artboard:
                closeMachine()
                sawArtboard = true
                artboardName = object.strings[componentName] ?? ""
                artboards.append(
                    DiscoveredArtboard(
                        name: artboardName,
                        viewModelIndex: boundViewModelIndex(object.uints[artboardViewModelId]),
                        machines: []
                    )
                )
            case stateMachine:
                closeMachine()
                open = DiscoveredMachine(
                    artboardName: artboardName,
                    name: object.strings[animationName] ?? "",
                    inputs: []
                )
            case numberInput, boolInput, triggerInput:
                guard open != nil else { continue }
                let kind: RiveInputKind
                switch object.type {
                case numberInput: kind = .number
                case boolInput: kind = .boolean
                default: kind = .trigger
                }
                open?.inputs.append(DiscoveredInput(name: object.strings[inputName] ?? "", kind: kind))
            case viewModel:
                viewModels.append(
                    DiscoveredViewModel(
                        name: object.strings[propertyName] ?? "",
                        properties: [],
                        hasDefaultInstance: false
                    )
                )
            case viewModelInstance:
                // File-level instances are those the runtime lists before the first artboard.
                // The first one for a View Model is `defaultInstance()`.
                guard !sawArtboard else { continue }
                let index = instanceViewModelIndex(object.uints[instanceViewModelId])
                guard viewModels.indices.contains(index), !viewModels[index].hasDefaultInstance else { continue }
                viewModels[index].hasDefaultInstance = true
            default:
                guard let kind = viewModelPropertyKind(object.type), !viewModels.isEmpty else { continue }
                viewModels[viewModels.count - 1].properties.append(
                    DiscoveredInput(name: object.strings[propertyName] ?? "", kind: kind)
                )
            }
        }
        closeMachine()
        return RivDescription(artboards: artboards, viewModels: viewModels)
    }
}

/// Artboard property 583. Absent, or the unset sentinel, means no bound View Model. Zero is the first View Model.
private func boundViewModelIndex(_ raw: UInt64?) -> Int? {
    guard let raw, raw != 0xFFFF_FFFF, raw <= UInt64(Int.max) else { return nil }
    return Int(raw)
}

/// Instance property 566 defaults to 0 when the exporter omits it.
private func instanceViewModelIndex(_ raw: UInt64?) -> Int {
    let value = raw ?? 0
    guard value != 0xFFFF_FFFF, value <= UInt64(Int.max) else { return -1 }
    return Int(value)
}

/// Schema objects on a View Model. Instance values (442, 449, 501, …) are a different set and are ignored.
private func viewModelPropertyKind(_ type: Int) -> RiveInputKind? {
    switch type {
    case 431: return .number
    case 448: return .boolean
    case 502: return .trigger
    case 430, 434, 436, 439, 440, 443, 509, 511, 563, 564, 584, 585, 598, 1034, 1043:
        return .other
    default:
        return nil
    }
}

private struct RivHeader {
    var major: Int
    var toc: [UInt16: RivFieldKind]
}

private struct RivObject {
    var type: Int
    var strings: [UInt16: String]
    var uints: [UInt16: UInt64]
}

private struct Reader {
    var data: Data
    var index: Int = 0

    var hasMore: Bool { index < data.count }

    mutating func readHeader() throws -> RivHeader {
        guard data.count >= 4 else { throw RivReadError.truncated }
        guard data[0] == 0x52, data[1] == 0x49, data[2] == 0x56, data[3] == 0x45 else {
            throw RivReadError.badHeader
        }
        index = 4
        let major = try Int(readVarUInt())
        _ = try readVarUInt()
        _ = try readVarUInt()
        var keys: [UInt16] = []
        while true {
            let key = try readVarUInt()
            if key == 0 { break }
            guard key <= UInt64(UInt16.max) else { throw RivReadError.valueTooLarge }
            keys.append(UInt16(key))
        }
        var toc: [UInt16: RivFieldKind] = [:]
        if !keys.isEmpty {
            var word: UInt32 = 0
            var bit = 8
            for key in keys {
                if bit == 8 {
                    word = try readUInt32()
                    bit = 0
                }
                let field = Int((word >> bit) & 3)
                bit += 2
                switch field {
                case 0: toc[key] = .varuint
                case 1: toc[key] = .bytes
                case 2: toc[key] = .float
                default: toc[key] = .color
                }
            }
        }
        return RivHeader(major: major, toc: toc)
    }

    mutating func readObject(toc: [UInt16: RivFieldKind]) throws -> RivObject {
        let type = try Int(readVarUInt())
        var strings: [UInt16: String] = [:]
        var uints: [UInt16: UInt64] = [:]
        while true {
            let rawKey = try readVarUInt()
            if rawKey == 0 { break }
            guard rawKey <= UInt64(UInt16.max) else { throw RivReadError.valueTooLarge }
            let key = UInt16(rawKey)
            let kind = RivPropertyTypes.kindByKey[key] ?? toc[key]
            guard let kind else { throw RivReadError.unknownProperty(key) }
            switch kind {
            case .varuint:
                uints[key] = try readVarUInt()
            case .bytes:
                let count = try readVarUInt()
                guard count <= 8_000_000 else { throw RivReadError.valueTooLarge }
                let bytes = try readBytes(Int(count))
                if let text = String(data: bytes, encoding: .utf8) {
                    strings[key] = text
                }
            case .float, .color:
                try skip(4)
            case .bool:
                try skip(1)
            }
        }
        return RivObject(type: type, strings: strings, uints: uints)
    }

    mutating func readVarUInt() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        for _ in 0..<10 {
            let byte = try readByte()
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        throw RivReadError.valueTooLarge
    }

    mutating func readUInt32() throws -> UInt32 {
        let bytes = try readBytes(4)
        return UInt32(bytes[0])
            | (UInt32(bytes[1]) << 8)
            | (UInt32(bytes[2]) << 16)
            | (UInt32(bytes[3]) << 24)
    }

    mutating func readBytes(_ count: Int) throws -> Data {
        guard count >= 0, index + count <= data.count else { throw RivReadError.truncated }
        let slice = data[index..<(index + count)]
        index += count
        return Data(slice)
    }

    mutating func readByte() throws -> UInt8 {
        guard index < data.count else { throw RivReadError.truncated }
        let byte = data[index]
        index += 1
        return byte
    }

    mutating func skip(_ count: Int) throws {
        guard count >= 0, index + count <= data.count else { throw RivReadError.truncated }
        index += count
    }
}
