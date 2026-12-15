import Foundation
import Testing
@testable import CISnapshot

// Quy trình ảnh mẫu (Bài 22): ghi lần đầu, ghi lại, so khớp, báo đỏ. Chạy trong thư mục tạm, nên
// kiểm tra được cả việc ghi file mà không cần Mac.

/// Thư mục tạm riêng cho từng test (Swift Testing chạy song song), tự xoá khi xong.
private struct TemporaryFolders {
    let root: URL
    var references: URL { root.appendingPathComponent("__Snapshots__", isDirectory: true) }
    var output: URL { root.appendingPathComponent("screenshots", isDirectory: true) }

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CISnapshotTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    func verifier(recording: Bool = false, withOutput: Bool = true) -> SnapshotVerifier {
        SnapshotVerifier(configuration: SnapshotConfiguration(
            referenceDirectory: references, outputDirectory: withOutput ? output : nil, isRecording: recording,
            tolerance: SnapshotTolerance(maxColorDelta: 8, maxDifferentPixelRatio: 0.05)
        ))
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    func newFile(_ name: String) -> URL {
        output.appendingPathComponent("snapshots-new/\(name).png")
    }

    func failedFile(_ name: String) -> URL {
        output.appendingPathComponent("snapshots-failed/\(name)")
    }
}

/// Ảnh 10×10 (100 pixel) màu xám, `changed` pixel đầu tiên (đọc từ trái sang phải, trên xuống dưới) đổi sang đỏ.
private func sample(changed: Int = 0) throws -> SnapshotImage {
    var image = try SnapshotImage(width: 10, height: 10, fill: .init(red: 200, green: 200, blue: 200))
    for index in 0..<changed {
        image[index % 10, index / 10] = .init(red: 255, green: 0, blue: 0)
    }
    return image
}

struct SnapshotVerifierTests {
    /// Lần chạy đầu tiên trên CI: chưa có ảnh mẫu thì ghi ảnh mới, và test KHÔNG đỏ.
    @Test func missingReferenceIsRecordedWithoutFailing() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }

        let result = try folders.verifier().verify(sample(), named: "dong-job-sang")
        #expect(result.kind == .recordedMissingReference)
        #expect(!result.isFailure)
        #expect(result.message.contains("Chưa có ảnh mẫu dong-job-sang"))
        #expect(folders.exists(folders.references.appendingPathComponent("dong-job-sang.png")))
        #expect(folders.exists(folders.newFile("dong-job-sang")))
        #expect(result.attachments.map(\.name) == ["dong-job-sang-thuc-te.png"])

        // Lần sau so với ảnh vừa ghi: khớp
        #expect(try folders.verifier().verify(sample(), named: "dong-job-sang").kind == .matched)
    }

    /// Chạy trên máy (không có SCREENSHOT_DIR): chỉ ghi vào thư mục ảnh mẫu.
    @Test func recordsOnlyReferenceWithoutOutputDirectory() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }

        _ = try folders.verifier(withOutput: false).verify(sample(), named: "widget")
        #expect(folders.exists(folders.references.appendingPathComponent("widget.png")))
        #expect(!folders.exists(folders.output))
    }

    @Test func matchingImagePassesWithoutAttachments() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }
        _ = try folders.verifier().verify(sample(), named: "widget")

        // 4 pixel khác trên 100 = 4%, dưới ngưỡng 5% của test này
        let result = try folders.verifier().verify(sample(changed: 4), named: "widget")
        #expect(result.kind == .matched)
        #expect(result.attachments.isEmpty)
        #expect(!folders.exists(folders.failedFile("widget.png")))
    }

    /// Khác quá ngưỡng: test đỏ, đính kèm 3 ảnh và ghi chúng vào snapshots-failed.
    @Test func mismatchFailsWithThreeImages() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }
        _ = try folders.verifier().verify(sample(), named: "thong-ke-toi")

        let result = try folders.verifier().verify(sample(changed: 6), named: "thong-ke-toi")
        #expect(result.kind == .mismatched)
        #expect(result.isFailure)
        #expect(result.message.contains("6/100 pixel lệch quá 8/255 (6.000%, ngưỡng 5.000%)"))
        #expect(result.message.contains("vùng khác x 0–5, y 0–0"))
        #expect(result.attachments.map(\.name)
            == ["thong-ke-toi-thuc-te.png", "thong-ke-toi-mau.png", "thong-ke-toi-khac-biet.png"])
        for file in ["thong-ke-toi.png", "thong-ke-toi-mau.png", "thong-ke-toi-khac-biet.png"] {
            #expect(folders.exists(folders.failedFile(file)), "thiếu \(file)")
        }

        // Ảnh "thực tế" trong snapshots-failed chính là ảnh vừa vẽ: lấy làm ảnh mẫu mới được ngay
        let saved = try PNGCodec.decode(Data(contentsOf: folders.failedFile("thong-ke-toi.png")))
        #expect(try saved == sample(changed: 6))
        // Test đỏ không được ghi đè ảnh mẫu
        let reference = try PNGCodec.decode(Data(contentsOf: folders.references.appendingPathComponent("thong-ke-toi.png")))
        #expect(try reference == sample())
    }

    @Test func differentSizeFails() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }
        _ = try folders.verifier().verify(sample(), named: "widget")

        let result = try folders.verifier().verify(SnapshotImage(width: 10, height: 12, fill: .white), named: "widget")
        #expect(result.kind == .differentSize)
        #expect(result.isFailure)
        #expect(result.message.contains("10×12, ảnh mẫu 10×10"))
        #expect(result.attachments.count == 2)
    }

    /// Ảnh mẫu hỏng (ví dụ con trỏ Git LFS thay vì ảnh): báo đỏ rõ ràng, không crash.
    @Test func unreadableReferenceFails() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }
        try FileManager.default.createDirectory(at: folders.references, withIntermediateDirectories: true)
        try Data("version https://git-lfs.github.com/spec/v1".utf8)
            .write(to: folders.references.appendingPathComponent("widget.png"))

        let result = try folders.verifier().verify(sample(), named: "widget")
        #expect(result.kind == .unreadableReference)
        #expect(result.isFailure)
        #expect(result.message.contains("Không phải file PNG"))
    }

    /// SNAPSHOT_RECORD=1: ghi đè ảnh mẫu cũ (kể cả khi khác), không đỏ.
    @Test func recordModeOverwritesReference() throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }
        _ = try folders.verifier().verify(sample(), named: "widget")

        let result = try folders.verifier(recording: true).verify(sample(changed: 50), named: "widget")
        #expect(result.kind == .recordedOnRequest)
        #expect(!result.isFailure)
        #expect(folders.exists(folders.newFile("widget")))
        let reference = try PNGCodec.decode(Data(contentsOf: folders.references.appendingPathComponent("widget.png")))
        #expect(try reference == sample(changed: 50))
    }

    @Test(arguments: ["Dòng job", "dong job", "dong/job", "-dong", "", "DONG"])
    func rejectsUnsafeNames(name: String) throws {
        let folders = try TemporaryFolders()
        defer { folders.remove() }
        #expect(throws: SnapshotError.invalidSnapshotName(name)) {
            try folders.verifier().verify(sample(), named: name)
        }
    }
}

struct SnapshotConfigurationTests {
    private let references = URL(fileURLWithPath: "refs", isDirectory: true)

    @Test func readsEnvironment() {
        let configuration = SnapshotConfiguration.fromEnvironment(
            referenceDirectory: references,
            environment: ["SNAPSHOT_RECORD": "1", "SCREENSHOT_DIR": "shots"]
        )
        #expect(configuration.isRecording)
        #expect(configuration.outputDirectory?.lastPathComponent == "shots")
        #expect(configuration.tolerance == .standard)
    }

    @Test func missingVariablesMeanCompareAndNoCopies() {
        let configuration = SnapshotConfiguration.fromEnvironment(referenceDirectory: references, environment: [:])
        #expect(!configuration.isRecording)
        #expect(configuration.outputDirectory == nil)
        let empty = SnapshotConfiguration.fromEnvironment(referenceDirectory: references, environment: ["SCREENSHOT_DIR": ""])
        #expect(empty.outputDirectory == nil)
    }

    /// Input boolean của workflow tắt thường thành chuỗi rỗng hoặc "false".
    @Test(arguments: [("1", true), ("true", true), (" YES ", true), ("0", false), ("false", false), ("", false)])
    func recordFlagValues(value: String, enabled: Bool) {
        #expect(SnapshotConfiguration.isEnabled(value) == enabled)
    }

    @Test(arguments: [(0.0, "0.000%"), (0.001, "0.100%"), (0.0123456, "1.235%"), (1.0, "100.000%")])
    func percentIsFormattedTheSameEverywhere(ratio: Double, text: String) {
        #expect(SnapshotVerifier.percent(ratio) == text)
    }
}
