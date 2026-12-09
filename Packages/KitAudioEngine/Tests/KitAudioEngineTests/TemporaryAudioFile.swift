import Foundation

/// 测试用的临时音频文件：自己在临时目录里拼一个 16 位 PCM 的 WAV 头，再写一段静音。
///
/// 手写 PCM 头而不是用 `AVAudioFile` 写，是为了让「时长」「声道数」「采样率」这几个被测值
/// 完全由测试自己决定，不受系统编码器行为的影响。
final class TemporaryAudioFile {
    let url: URL
    private let directory: URL

    init(
        sampleRate: Int = 44_100,
        channels: Int = 1,
        seconds: Double = 1
    ) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("KitAudioEngineTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("silence.wav")

        let frames = Int((Double(sampleRate) * seconds).rounded())
        try Self.wavData(frames: frames, sampleRate: sampleRate, channels: channels).write(to: url)
    }

    /// 写一个内容完全不是音频的文件，用来验证「解码失败」这条路径。
    static func makeUnreadableFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("KitAudioEngineTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("broken.wav")
        try Data("这不是音频文件，只是一段用来让解码器失败的文本。".utf8).write(to: url)
        return url
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func wavData(frames: Int, sampleRate: Int, channels: Int) -> Data {
        let bitsPerSample = 16
        let blockAlign = channels * bitsPerSample / 8
        let byteRate = sampleRate * blockAlign
        let dataSize = frames * blockAlign

        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        data.appendLittleEndian(UInt32(36 + dataSize))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(UInt16(1))
        data.appendLittleEndian(UInt16(channels))
        data.appendLittleEndian(UInt32(sampleRate))
        data.appendLittleEndian(UInt32(byteRate))
        data.appendLittleEndian(UInt16(blockAlign))
        data.appendLittleEndian(UInt16(bitsPerSample))
        data.append(contentsOf: Array("data".utf8))
        data.appendLittleEndian(UInt32(dataSize))
        // 采样值全 0 就是静音：内容对测试无意义，帧数才是被断言的对象。
        data.append(Data(count: dataSize))
        return data
    }
}

private extension Data {
    mutating func appendLittleEndian(_ value: UInt16) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }

    mutating func appendLittleEndian(_ value: UInt32) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
