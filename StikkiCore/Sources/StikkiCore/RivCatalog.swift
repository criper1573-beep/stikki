import Foundation

public enum RivReadError: Error, Equatable {
    case truncated
    case badHeader
    case unsupportedMajor(Int)
    case unknownProperty(UInt16)
    case valueTooLarge
}

/// Reads artboard names, state-machine names, and classic state-machine inputs out of a `.riv`.
/// Enough to reject a file that does not follow the character standard before the Apple runtime loads it.
public enum RivCatalog {
    public static func machines(in data: Data) throws -> [DiscoveredMachine] {
        var reader = Reader(data: data)
        let header = try reader.readHeader()
        guard header.major == 7 else { throw RivReadError.unsupportedMajor(header.major) }

        let artboard = 1
        let stateMachine = 53
        let numberInput = 56
        let triggerInput = 58
        let boolInput = 59
        let componentName = UInt16(4)
        let animationName = UInt16(55)
        let inputName = UInt16(138)

        var artboardName = ""
        var open: DiscoveredMachine?
        var machines: [DiscoveredMachine] = []

        func closeMachine() {
            if let open {
                machines.append(open)
            }
            open = nil
        }

        while reader.hasMore {
            let object = try reader.readObject(toc: header.toc)
            switch object.type {
            case artboard:
                closeMachine()
                artboardName = object.strings[componentName] ?? ""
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
            default:
                break
            }
        }
        closeMachine()
        return machines
    }
}

private struct RivHeader {
    var major: Int
    var toc: [UInt16: RivFieldKind]
}

private struct RivObject {
    var type: Int
    var strings: [UInt16: String]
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
        while true {
            let rawKey = try readVarUInt()
            if rawKey == 0 { break }
            guard rawKey <= UInt64(UInt16.max) else { throw RivReadError.valueTooLarge }
            let key = UInt16(rawKey)
            let kind = RivPropertyTypes.kindByKey[key] ?? toc[key]
            guard let kind else { throw RivReadError.unknownProperty(key) }
            switch kind {
            case .varuint:
                _ = try readVarUInt()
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
        return RivObject(type: type, strings: strings)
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
