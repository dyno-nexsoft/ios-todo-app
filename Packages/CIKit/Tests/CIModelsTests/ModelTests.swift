import Foundation
import Testing
@testable import CIModels

struct CIDateTests {
    @Test func parsesMicroseconds() throws {
        // JSONDecoder.iso8601 mặc định KHÔNG đọc được giây lẻ 6 chữ số này
        let date = try #require(CIDate.parse("2026-12-13T19:09:21.668286Z"))
        #expect(abs(date.timeIntervalSince1970 - 1_797_188_961.668) < 0.001)
    }

    @Test func parsesWithoutFraction() {
        #expect(CIDate.parse("2026-12-13T19:09:21Z") != nil)
    }

    @Test(arguments: [
        ("2026-12-13T19:09:21.668286Z", "2026-12-13T19:09:21.668Z"),
        ("2026-12-13T19:09:21.5Z", "2026-12-13T19:09:21.500Z"),
        ("2026-12-13T19:09:21Z", "2026-12-13T19:09:21Z"),
    ])
    func normalizesFraction(input: String, expected: String) {
        #expect(CIDate.normalizedFraction(input) == expected)
    }
}

// MARK: - Decode JSON của máy chủ

struct JSONValueTests {
    @Test func roundTrips() throws {
        let value: JSONValue = .object([
            "name": .string("ci"), "count": .number(42), "ok": .bool(true),
            "tags": .array([.string("a")]), "none": .null,
        ])
        let data = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == value)
        // Số nguyên được gửi là 42, không phải 42.0
        #expect(String(decoding: data, as: UTF8.self).contains("42") &&
            !String(decoding: data, as: UTF8.self).contains("42.0"))
    }

    @Test func boolIsNotDecodedAsNumber() throws {
        #expect(try JSONDecoder().decode(JSONValue.self, from: Data("true".utf8)) == .bool(true))
    }

    @Test func displayText() {
        #expect(JSONValue.number(3).displayText == "3")
        #expect(JSONValue.array([.string("a"), .string("b")]).displayText == "a, b")
    }
}

// MARK: - Log

struct LogTextTests {
    @Test func keepsIncompleteCharacterForLater() {
        // "ệ" = 3 byte E1 BB 87. Cắt giữa chừng thì giữ lại 2 byte đầu.
        let data = Data("aệ".utf8).dropLast()
        let (complete, remainder) = LogText.splitCompleteUTF8(Data(data))
        #expect(complete == Data("a".utf8))
        #expect(remainder == Data([0xE1, 0xBB]))
    }

    @Test func completeTextHasNoRemainder() {
        let data = Data("Thành công ✅".utf8)
        let (complete, remainder) = LogText.splitCompleteUTF8(data)
        #expect(complete == data)
        #expect(remainder.isEmpty)
    }

    @Test func stripsANSIColors() {
        #expect(LogText.stripANSI("\u{1B}[32m✔ OK\u{1B}[0m") == "✔ OK")
    }
}

struct LogBufferTests {
    @Test func joinsLinesAcrossChunks() {
        var buffer = LogBuffer()
        buffer.append(Data("line 1\nli".utf8))
        #expect(buffer.lines == ["line 1"])
        #expect(buffer.partialLine == "li")
        #expect(buffer.displayLines == ["line 1", "li"])

        buffer.append(Data("ne 2\n".utf8))
        #expect(buffer.lines == ["line 1", "line 2"])
        #expect(buffer.partialLine.isEmpty)
    }

    @Test func joinsMultibyteCharacterSplitAcrossChunks() {
        var buffer = LogBuffer()
        buffer.append(Data([0x4C, 0xE1, 0xBB]))   // "L" + nửa đầu chữ "ệ"
        buffer.append(Data([0x87, 0x0A]))          // nửa sau + "\n"
        #expect(buffer.lines == ["Lệ"])
    }

    @Test func carriageReturnOverwritesLine() {
        var buffer = LogBuffer()
        buffer.append(Data("10%\r50%\r100%\r\ndone\n".utf8))
        #expect(buffer.lines == ["100%", "done"])
    }

    @Test func dropsOldestLinesOverLimit() {
        var buffer = LogBuffer(maxLines: 2)
        buffer.append(Data("a\nb\nc\n".utf8))
        #expect(buffer.lines == ["b", "c"])
    }
}
