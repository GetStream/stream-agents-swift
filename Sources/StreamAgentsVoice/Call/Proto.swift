//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

/// The protobuf wire format, as much of it as the SFU's messages use: varints, 32-bit floats and
/// length-delimited fields (strings, nested messages, packed repeated enums).
///
/// Written by hand rather than with SwiftProtobuf, which was about 1.1 MiB of a voice app for a
/// dozen messages. The messages are in `SFUMessages.swift`, with the field numbers of
/// GetStream/protocol's `video/sfu` protos.
struct ProtoWriter {
    private(set) var data = Data()

    /// A varint field. Proto3 leaves out a zero, as it leaves out every default.
    mutating func varint(_ field: Int, _ value: UInt64) {
        guard value != 0 else { return }
        tag(field, wire: 0)
        raw(value)
    }

    /// An `int32` or enum field. A negative one is ten bytes, sign-extended, as protobuf writes it.
    mutating func int(_ field: Int, _ value: Int32) {
        varint(field, UInt64(bitPattern: Int64(value)))
    }

    mutating func uint(_ field: Int, _ value: UInt32) {
        varint(field, UInt64(value))
    }

    mutating func bool(_ field: Int, _ value: Bool) {
        varint(field, value ? 1 : 0)
    }

    mutating func string(_ field: Int, _ value: String) {
        guard !value.isEmpty else { return }
        bytes(field, Data(value.utf8))
    }

    /// A nested message, written even when it is empty: in a `oneof`, such as a health check
    /// request, an empty message is the whole of what is said.
    mutating func message(_ field: Int, _ write: (inout ProtoWriter) -> Void) {
        var nested = ProtoWriter()
        write(&nested)
        bytes(field, nested.data)
    }

    private mutating func bytes(_ field: Int, _ value: Data) {
        tag(field, wire: 2)
        raw(UInt64(value.count))
        data.append(value)
    }

    private mutating func tag(_ field: Int, wire: UInt64) {
        raw(UInt64(field) << 3 | wire)
    }

    private mutating func raw(_ value: UInt64) {
        var value = value
        while value >= 0x80 {
            data.append(UInt8(value & 0x7F) | 0x80)
            value >>= 7
        }
        data.append(UInt8(value))
    }
}

/// Reads a message a field at a time. A field of a number the caller does not know is skipped
/// by its wire type, so a field the SFU adds later is no failure.
struct ProtoReader {
    enum Value {
        case varint(UInt64)
        case fixed64(UInt64)
        case bytes(Data)
        case fixed32(UInt32)

        var uint64: UInt64 {
            switch self {
            case .varint(let value), .fixed64(let value): value
            case .fixed32(let value): UInt64(value)
            case .bytes: 0
            }
        }

        /// An `int32` or enum: the low 32 bits of the varint, as protobuf reads it.
        var int32: Int32 { Int32(truncatingIfNeeded: uint64) }
        var uint32: UInt32 { UInt32(truncatingIfNeeded: uint64) }
        var bool: Bool { uint64 != 0 }
        var float: Float {
            if case .fixed32(let bits) = self { return Float(bitPattern: bits) }
            return 0
        }
        var data: Data {
            if case .bytes(let data) = self { return data }
            return Data()
        }
        var string: String { String(decoding: data, as: UTF8.self) }

        /// A repeated enum, packed as proto3 writes it or one value to a field as proto2 did.
        var int32s: [Int32] {
            switch self {
            case .bytes(let data):
                var reader = ProtoReader(data)
                var values: [Int32] = []
                while let value = try? reader.rawVarint() {
                    values.append(Int32(truncatingIfNeeded: value))
                }
                return values
            default:
                return [int32]
            }
        }
    }

    struct Malformed: Error {}

    private let data: Data
    private var index: Data.Index

    init(_ data: Data) {
        self.data = data
        index = data.startIndex
    }

    /// The next field, or nil at the end. Throws on a message cut short or a wire type protobuf
    /// does not have.
    mutating func next() throws -> (field: Int, value: Value)? {
        guard index < data.endIndex else { return nil }
        let key = try rawVarint()
        let field = Int(truncatingIfNeeded: key >> 3)
        guard field > 0 else { throw Malformed() }
        switch key & 7 {
        case 0:
            return (field, .varint(try rawVarint()))
        case 1:
            return (field, .fixed64(try little(8)))
        case 2:
            let length = try rawVarint()
            guard length <= UInt64(data.endIndex - index) else { throw Malformed() }
            let end = index + Int(length)
            defer { index = end }
            return (field, .bytes(data[index..<end]))
        case 5:
            return (field, .fixed32(UInt32(try little(4))))
        default:
            throw Malformed()
        }
    }

    fileprivate mutating func rawVarint() throws -> UInt64 {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard index < data.endIndex, shift < 64 else { throw Malformed() }
            let byte = data[index]
            index += 1
            value |= UInt64(byte & 0x7F) << shift
            if byte < 0x80 { return value }
            shift += 7
        }
    }

    private mutating func little(_ count: Int) throws -> UInt64 {
        guard data.endIndex - index >= count else { throw Malformed() }
        var value: UInt64 = 0
        for offset in 0..<count {
            value |= UInt64(data[index + offset]) << (8 * UInt64(offset))
        }
        index += count
        return value
    }
}

/// A message read from the wire.
protocol ProtoDecodable {
    init(proto reader: inout ProtoReader) throws
}

extension ProtoDecodable {
    init(proto data: Data) throws {
        var reader = ProtoReader(data)
        try self.init(proto: &reader)
    }
}

/// A message written to the wire.
protocol ProtoEncodable {
    func write(to writer: inout ProtoWriter)
}

extension ProtoEncodable {
    var protoData: Data {
        var writer = ProtoWriter()
        write(to: &writer)
        return writer.data
    }
}

extension ProtoWriter {
    mutating func message(_ field: Int, _ value: some ProtoEncodable) {
        message(field) { value.write(to: &$0) }
    }
}
