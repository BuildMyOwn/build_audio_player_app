import AVFoundation
import Foundation
import Testing

/// 测试用的临时目录，名字带 UUID，测试之间不会互相踩。
func makeTemporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PluginLibraryTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// 用 `AVAudioFile` 写一段静音 WAV：手搓的字节头不一定被 AVFoundation 认，
/// 走官方写入路径才能拿到一个真的读得出时长的文件。
func writeSilentWav(at url: URL, seconds: Double = 1) throws {
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
    let frames = AVAudioFrameCount(seconds * format.sampleRate)
    let file = try AVAudioFile(forWriting: url, settings: format.settings)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    if let channel = buffer.floatChannelData?[0] {
        memset(channel, 0, Int(frames) * MemoryLayout<Float>.size)
    }
    try file.write(from: buffer)
}
