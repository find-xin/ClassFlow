import Foundation
import Testing
@testable import ClassFlowCore

@Suite("ZipArchiveTests")
struct ZipArchiveTests {
    let zip = ZipArchive()

    @Test("Encode and extract files with CRC32 integrity")
    func testZipRoundtrip() throws {
        let file1 = "hello.txt"
        let data1 = "Hello, ClassFlow Native Timetable!".data(using: .utf8)!

        let file2 = "folder/data.json"
        let data2 = "{\"status\": \"ok\", \"count\": 42}".data(using: .utf8)!

        let file3 = "empty.bin"
        let data3 = Data()

        let archiveData = zip.createArchive(files: [
            file1: data1,
            file2: data2,
            file3: data3
        ])

        #expect(archiveData.count > 0)

        // Extract
        let extracted = try zip.extractArchive(data: archiveData)
        #expect(extracted.count == 3)
        #expect(extracted[file1] == data1)
        #expect(extracted[file2] == data2)
        #expect(extracted[file3] == data3)
    }

    @Test("Detect invalid or corrupted ZIP archive")
    func testCorruptedArchiveThrows() {
        let garbage = Data([0x01, 0x02, 0x03, 0x04])
        #expect(throws: Error.self) {
            try zip.extractArchive(data: garbage)
        }
    }

    @Test("Reject entries whose declared uncompressed size exceeds the safety cap")
    func testOversizedUncompressedEntryRejected() throws {
        var archive = zip.createArchive(files: ["a.txt": Data("hello".utf8)])
        let eocd = try #require(findEOCD(in: archive))
        let centralOffset = Int(readUInt32LE(archive, at: eocd + 16))
        #expect(readUInt32LE(archive, at: centralOffset) == 0x02014b50)

        // Pretend the stored entry is deflated with a forged 2 GB uncompressed size.
        writeUInt16LE(8, into: &archive, at: centralOffset + 10)
        writeUInt32LE(0x7FFF_FFFF, into: &archive, at: centralOffset + 24)

        #expect(throws: ZipArchive.ZipError.self) {
            _ = try zip.extractArchive(data: archive)
        }
    }

    @Test("Reject central directory and local header offsets outside the archive")
    func testOutOfBoundsOffsetsRejected() throws {
        let original = zip.createArchive(files: ["a.txt": Data("hello".utf8)])

        var badCentral = original
        let centralEOCD = try #require(findEOCD(in: badCentral))
        writeUInt32LE(0xFFFF_FFF0, into: &badCentral, at: centralEOCD + 16)
        #expect(throws: ZipArchive.ZipError.self) {
            _ = try zip.extractArchive(data: badCentral)
        }

        var badLocal = original
        let localEOCD = try #require(findEOCD(in: badLocal))
        let centralOffset = Int(readUInt32LE(badLocal, at: localEOCD + 16))
        writeUInt32LE(UInt32(badLocal.count + 64), into: &badLocal, at: centralOffset + 42)
        #expect(throws: ZipArchive.ZipError.self) {
            _ = try zip.extractArchive(data: badLocal)
        }
    }

    @Test("Reject truncated end-of-central-directory and file names")
    func testTruncatedStructuresRejected() throws {
        let archive = zip.createArchive(files: ["a.txt": Data("hello".utf8)])
        #expect(throws: ZipArchive.ZipError.self) {
            _ = try zip.extractArchive(data: Data(archive.prefix(12)))
        }

        var forgedName = archive
        let eocd = try #require(findEOCD(in: forgedName))
        let centralOffset = Int(readUInt32LE(forgedName, at: eocd + 16))
        writeUInt16LE(0xFFFF, into: &forgedName, at: centralOffset + 28)
        #expect(throws: ZipArchive.ZipError.self) {
            _ = try zip.extractArchive(data: forgedName)
        }
    }

    @Test("Corrupted stored payload fails CRC-32 validation")
    func testCorruptedPayloadRejected() throws {
        var archive = zip.createArchive(files: ["a.txt": Data("hello".utf8)])
        // Local header is 30 bytes + 5-byte filename; payload starts at offset 35.
        archive[35] ^= 0xFF
        do {
            _ = try zip.extractArchive(data: archive)
            Issue.record("Expected CRC mismatch for tampered payload")
        } catch let error as ZipArchive.ZipError {
            if case .crcMismatch = error {} else {
                Issue.record("Expected crcMismatch, got \(error)")
            }
        }
    }

    @Test("Archive creation is deterministic regardless of dictionary insertion order")
    func testDeterministicArchiveOrdering() {
        let first: [String: Data] = ["b.txt": Data("B".utf8), "a.txt": Data("A".utf8)]
        let second: [String: Data] = ["a.txt": Data("A".utf8), "b.txt": Data("B".utf8)]
        #expect(zip.createArchive(files: first) == zip.createArchive(files: second))
    }
}

// MARK: - Byte Patching Helpers

private func findEOCD(in data: Data) -> Int? {
    guard data.count >= 22 else { return nil }
    for offset in stride(from: data.count - 22, through: 0, by: -1) {
        if readUInt32LE(data, at: offset) == 0x06054b50 {
            return offset
        }
    }
    return nil
}

private func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
    guard offset >= 0, offset + 4 <= data.count else { return 0 }
    return UInt32(data[offset])
        | (UInt32(data[offset + 1]) << 8)
        | (UInt32(data[offset + 2]) << 16)
        | (UInt32(data[offset + 3]) << 24)
}

private func writeUInt16LE(_ value: UInt16, into data: inout Data, at offset: Int) {
    guard offset >= 0, offset + 2 <= data.count else { return }
    data[offset] = UInt8(value & 0xFF)
    data[offset + 1] = UInt8((value >> 8) & 0xFF)
}

private func writeUInt32LE(_ value: UInt32, into data: inout Data, at offset: Int) {
    guard offset >= 0, offset + 4 <= data.count else { return }
    data[offset] = UInt8(value & 0xFF)
    data[offset + 1] = UInt8((value >> 8) & 0xFF)
    data[offset + 2] = UInt8((value >> 16) & 0xFF)
    data[offset + 3] = UInt8((value >> 24) & 0xFF)
}
