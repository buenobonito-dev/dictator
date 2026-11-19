import AVFoundation
import Foundation

/// Audio de cada dictado (WAV de 16 kHz, en el Mac), para volver a escucharlo o transcribirlo.
enum AudioArchive {
    static let folder: URL = {
        let dir = AppInfo.dataDirectory.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    static let keepDays = 30

    static func url(for id: String) -> URL { folder.appendingPathComponent("\(id).wav") }
    static func exists(_ id: String) -> Bool { FileManager.default.fileExists(atPath: url(for: id).path) }

    static func save(_ samples: [Float], id: String) {
        guard !samples.isEmpty,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            buffer.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000,
                                       AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                                       AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        do {
            let file = try AVAudioFile(forWriting: url(for: id), settings: settings,
                                       commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        } catch {
            NSLog("Dictator: no se pudo guardar el audio: \(error)")
        }
    }

    static func load(_ id: String) -> [Float]? { try? MediaDecoder.samples(from: url(for: id)) }

    static func delete(_ id: String) { try? FileManager.default.removeItem(at: url(for: id)) }

    static func deleteAll() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Borra los audios de más de `keepDays` días (el texto se queda en el historial).
    static func prune() {
        let limit = Date().addingTimeInterval(-Double(keepDays) * 86_400)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for f in files {
            let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if d < limit { try? FileManager.default.removeItem(at: f) }
        }
    }

    static var totalSize: Int64 { ModelStorage.size(of: folder) }
}

/// Convierte cualquier audio o vídeo (wav, mp3, m4a, mp4, mov…) a muestras de 16 kHz mono.
enum MediaDecoder {
    static func samples(from url: URL) throws -> [Float] {
        let asset = AVURLAsset(url: url)
        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000,
                                       AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
                                       AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
                                       AVLinearPCMIsBigEndianKey: false]
        let tracks = asset.tracks(withMediaType: .audio)
        guard !tracks.isEmpty else {
            throw NSError(domain: "Dictator", code: 2, userInfo: [NSLocalizedDescriptionKey: L("El archivo no tiene audio.")])
        }
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: settings)
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? NSError(domain: "Dictator", code: 3) }
        var out: [Float] = []
        while let sb = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sb) {
            let len = CMBlockBufferGetDataLength(block)
            var chunk = [Float](repeating: 0, count: len / 4)
            chunk.withUnsafeMutableBytes { raw in
                _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: len, destination: raw.baseAddress!)
            }
            out.append(contentsOf: chunk)
        }
        if reader.status == .failed { throw reader.error ?? NSError(domain: "Dictator", code: 4) }
        return out
    }
}
