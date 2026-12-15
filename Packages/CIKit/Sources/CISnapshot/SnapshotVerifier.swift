import Foundation

/// Cấu hình của một lần chạy snapshot test: ảnh mẫu ở đâu, ghi ảnh mới ra đâu, có đang "ghi lại" không.
public struct SnapshotConfiguration: Equatable, Sendable {
    /// Biến môi trường bật chế độ ghi lại toàn bộ ảnh mẫu: `SNAPSHOT_RECORD=1`.
    /// Trên CI, xcodebuild chuyển `TEST_RUNNER_SNAPSHOT_RECORD` thành biến này trong tiến trình test.
    public static let recordVariable = "SNAPSHOT_RECORD"
    /// Thư mục ảnh của CI (cùng biến với ảnh chụp màn hình của UI test). Không có thì không ghi bản sao.
    public static let outputVariable = "SCREENSHOT_DIR"
    /// Ảnh mới (chưa có ảnh mẫu, hoặc đang ghi lại): `$SCREENSHOT_DIR/snapshots-new/<tên>.png`.
    public static let newFolderName = "snapshots-new"
    /// Ảnh của test đỏ: `$SCREENSHOT_DIR/snapshots-failed/<tên>.png` (thực tế), `-mau.png`, `-khac-biet.png`.
    public static let failedFolderName = "snapshots-failed"

    /// Thư mục chứa ảnh mẫu trong repo, ví dụ `CIAppTests/__Snapshots__`.
    public var referenceDirectory: URL
    /// Thư mục CI tải lên thành artifact (`SCREENSHOT_DIR`). `nil` khi chạy trên máy.
    public var outputDirectory: URL?
    /// Ghi đè ảnh mẫu bằng ảnh vừa vẽ thay vì so sánh.
    public var isRecording: Bool
    public var tolerance: SnapshotTolerance

    public init(
        referenceDirectory: URL,
        outputDirectory: URL? = nil,
        isRecording: Bool = false,
        tolerance: SnapshotTolerance = .standard
    ) {
        self.referenceDirectory = referenceDirectory
        self.outputDirectory = outputDirectory
        self.isRecording = isRecording
        self.tolerance = tolerance
    }

    /// Đọc `SNAPSHOT_RECORD` và `SCREENSHOT_DIR` từ biến môi trường của tiến trình test.
    public static func fromEnvironment(
        referenceDirectory: URL,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        tolerance: SnapshotTolerance = .standard
    ) -> SnapshotConfiguration {
        let output = environment[outputVariable].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        return SnapshotConfiguration(referenceDirectory: referenceDirectory, outputDirectory: output,
                                     isRecording: isEnabled(environment[recordVariable]), tolerance: tolerance)
    }

    /// "1", "true", "yes" (không phân biệt hoa thường) là bật. Rỗng, "0", "false"… là tắt: trong
    /// workflow, input tắt thường thành chuỗi rỗng.
    static func isEnabled(_ value: String?) -> Bool {
        guard let value = value?.trimmingCharacters(in: .whitespaces).lowercased() else { return false }
        return ["1", "true", "yes"].contains(value)
    }
}

/// Một file PNG để đính kèm vào kết quả test (Xcode hiện trong báo cáo test).
public struct SnapshotFile: Equatable, Sendable {
    public let name: String
    public let png: Data
}

/// Kết quả so một ảnh với ảnh mẫu.
public struct SnapshotResult: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Khớp ảnh mẫu (trong ngưỡng sai lệch).
        case matched
        /// Chưa có ảnh mẫu: đã ghi ảnh mới. KHÔNG làm đỏ test, để lần chạy CI đầu tiên tạo được ảnh mẫu.
        case recordedMissingReference
        /// Đang bật `SNAPSHOT_RECORD`: đã ghi đè ảnh mẫu. Không làm đỏ test.
        case recordedOnRequest
        /// Khác ảnh mẫu quá ngưỡng.
        case mismatched
        /// Khác kích thước ảnh mẫu.
        case differentSize
        /// Ảnh mẫu không đọc được (file hỏng, không phải PNG…).
        case unreadableReference
    }

    public let kind: Kind
    /// Câu giải thích để in ra log hoặc ghi vào lỗi của test.
    public let message: String
    /// Ảnh thực tế, ảnh mẫu, ảnh khác biệt (tuỳ trường hợp) để đính kèm.
    public let attachments: [SnapshotFile]

    /// Test phải đỏ.
    public var isFailure: Bool {
        switch kind {
        case .matched, .recordedMissingReference, .recordedOnRequest: false
        case .mismatched, .differentSize, .unreadableReference: true
        }
    }
}

/// So ảnh vừa vẽ với ảnh mẫu trong repo, và ghi các file ảnh cần thiết.
///
/// Toàn bộ quyết định (ghi ảnh mẫu lần đầu, ghi lại, so sánh, báo lỗi) nằm ở đây, chỉ dùng Foundation,
/// nên được unit test trên Windows bằng thư mục tạm. Phần chỉ có trên Apple (vẽ view thành ảnh, đính
/// kèm vào báo cáo của Xcode) nằm ở CIAppTests/ViewSnapshot.swift.
public struct SnapshotVerifier: Sendable {
    public let configuration: SnapshotConfiguration

    public init(configuration: SnapshotConfiguration) {
        self.configuration = configuration
    }

    /// File ảnh mẫu của một snapshot.
    public func referenceURL(for name: String) -> URL {
        configuration.referenceDirectory.appendingPathComponent("\(name).png")
    }

    /// - Parameter name: tên file, ví dụ "dong-job-sang" (chữ thường không dấu, số, dấu gạch ngang).
    /// - Throws: tên không hợp lệ, hoặc không ghi được file.
    public func verify(_ image: SnapshotImage, named name: String) throws -> SnapshotResult {
        try Self.validate(name: name)
        let actualPNG = PNGCodec.encode(image)
        let actualFile = SnapshotFile(name: "\(name)-thuc-te.png", png: actualPNG)
        let referencePath = referenceURL(for: name)

        if configuration.isRecording {
            let written = try record(actualPNG, named: name)
            return SnapshotResult(
                kind: .recordedOnRequest,
                message: "Đã ghi lại ảnh mẫu \(name) (\(SnapshotConfiguration.recordVariable) đang bật): \(written)",
                attachments: [actualFile]
            )
        }
        guard FileManager.default.fileExists(atPath: referencePath.path) else {
            let written = try record(actualPNG, named: name)
            return SnapshotResult(
                kind: .recordedMissingReference,
                message: "Chưa có ảnh mẫu \(name). Đã ghi ảnh mới: \(written). Kiểm tra ảnh rồi commit vào "
                    + "\(configuration.referenceDirectory.lastPathComponent)/\(name).png để làm ảnh mẫu.",
                attachments: [actualFile]
            )
        }

        return try compare(image, actualPNG: actualPNG, referencePNG: Data(contentsOf: referencePath), named: name)
    }

    /// So với ảnh mẫu đã có. Đỏ thì ghi ảnh thực tế, ảnh mẫu, ảnh khác biệt vào `snapshots-failed`.
    private func compare(_ image: SnapshotImage, actualPNG: Data, referencePNG: Data, named name: String) throws -> SnapshotResult {
        let actualFile = SnapshotFile(name: "\(name)-thuc-te.png", png: actualPNG)
        let reference: SnapshotImage
        do {
            reference = try PNGCodec.decode(referencePNG)
        } catch {
            try saveFailure(actualPNG, reference: nil, difference: nil, named: name)
            return SnapshotResult(kind: .unreadableReference,
                                  message: "Không đọc được ảnh mẫu \(name).png: \(error)",
                                  attachments: [actualFile])
        }
        let referenceFile = SnapshotFile(name: "\(name)-mau.png", png: referencePNG)

        guard let difference = ImageDiff.compare(reference: reference, actual: image, tolerance: configuration.tolerance) else {
            try saveFailure(actualPNG, reference: referencePNG, difference: nil, named: name)
            return SnapshotResult(
                kind: .differentSize,
                message: "Ảnh \(name) có kích thước \(image.width)×\(image.height), ảnh mẫu \(reference.width)×\(reference.height) "
                    + "pixel. View đổi kích thước, hoặc ảnh mẫu được vẽ với scale khác.",
                attachments: [actualFile, referenceFile]
            )
        }
        if difference.isWithinTolerance {
            return SnapshotResult(kind: .matched,
                                  message: "Ảnh \(name) khớp ảnh mẫu (\(Self.summary(of: difference)))",
                                  attachments: [])
        }

        let diffPNG = try PNGCodec.encode(ImageDiff.differenceImage(
            reference: reference, actual: image, maxColorDelta: configuration.tolerance.maxColorDelta
        ))
        try saveFailure(actualPNG, reference: referencePNG, difference: diffPNG, named: name)
        return SnapshotResult(
            kind: .mismatched,
            message: "Ảnh \(name) khác ảnh mẫu: \(Self.summary(of: difference)). Nếu thay đổi là cố ý, "
                + "thay ảnh mẫu bằng \(SnapshotConfiguration.failedFolderName)/\(name).png trong artifact.",
            attachments: [actualFile, referenceFile, SnapshotFile(name: "\(name)-khac-biet.png", png: diffPNG)]
        )
    }

    // MARK: - Ghi file

    /// Ghi ảnh làm ảnh mẫu (thư mục trong repo) và bản sao vào `snapshots-new` cho CI tải lên.
    /// - Returns: các đường dẫn đã ghi, để in ra log.
    private func record(_ png: Data, named name: String) throws -> String {
        var written: [URL] = []
        try write(png, to: referenceURL(for: name))
        written.append(referenceURL(for: name))
        if let output = configuration.outputDirectory {
            let copy = output.appendingPathComponent(SnapshotConfiguration.newFolderName, isDirectory: true)
                .appendingPathComponent("\(name).png")
            try write(png, to: copy)
            written.append(copy)
        }
        return written.map(\.path).joined(separator: ", ")
    }

    /// Ghi ảnh của test đỏ vào `snapshots-failed` để tải về xem, hoặc lấy làm ảnh mẫu mới.
    private func saveFailure(_ actual: Data, reference: Data?, difference: Data?, named name: String) throws {
        guard let output = configuration.outputDirectory else { return }
        let folder = output.appendingPathComponent(SnapshotConfiguration.failedFolderName, isDirectory: true)
        try write(actual, to: folder.appendingPathComponent("\(name).png"))
        if let reference { try write(reference, to: folder.appendingPathComponent("\(name)-mau.png")) }
        if let difference { try write(difference, to: folder.appendingPathComponent("\(name)-khac-biet.png")) }
    }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    // MARK: - Tiện ích

    /// Tên dùng làm tên file trên mọi hệ điều hành: không dấu cách, không dấu tiếng Việt, không "/".
    static func validate(name: String) throws {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
        guard let first = name.first, first != "-", name.allSatisfy(allowed.contains) else {
            throw SnapshotError.invalidSnapshotName(name)
        }
    }

    /// "1234/811200 pixel lệch quá 8/255 (0.152%, ngưỡng 0.100%), lệch màu lớn nhất 120/255, vùng khác x 10–50, y 20–31"
    static func summary(of difference: ImageDifference) -> String {
        var text = "\(difference.differentPixels)/\(difference.totalPixels) pixel lệch quá "
            + "\(difference.tolerance.maxColorDelta)/255 (\(percent(difference.differentRatio)), "
            + "ngưỡng \(percent(difference.tolerance.maxDifferentPixelRatio))), "
            + "lệch màu lớn nhất \(difference.maxChannelDelta)/255"
        if let region = difference.region {
            text += ", vùng khác x \(region.minColumn)–\(region.maxColumn), y \(region.minRow)–\(region.maxRow)"
        }
        return text
    }

    /// 0.00152 → "0.152%". Tự định dạng (không theo ngôn ngữ của máy) để log giống nhau ở mọi nơi.
    static func percent(_ ratio: Double) -> String {
        let thousandths = Int((ratio * 100_000).rounded())   // phần nghìn của phần trăm
        let whole = thousandths / 1_000
        let fraction = String(thousandths % 1_000)
        return "\(whole).\(String(repeating: "0", count: 3 - fraction.count))\(fraction)%"
    }
}
