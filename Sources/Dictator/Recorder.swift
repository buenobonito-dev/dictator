import AVFoundation
import Foundation

/// Nivel de voz compartido entre el hilo de audio y la animación del grabador.
final class LevelMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var recent: [Float] = []
    private var history: [Float] = []
    static let historyLength = 28

    func push(_ v: Float) {
        lock.lock(); defer { lock.unlock() }
        recent.append(v)
        if recent.count > 3 { recent.removeFirst(recent.count - 3) }
        history.append(v)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        recent = []
        history = []
    }

    /// Últimos niveles, del más antiguo al más reciente (para dibujar barras).
    var levels: [Float] {
        lock.lock(); defer { lock.unlock() }
        return history
    }

    /// Máximo de los últimos bloques (0…1).
    var peak: Float {
        lock.lock(); defer { lock.unlock() }
        return recent.max() ?? 0
    }
}

/// Graba del micrófono a 16 kHz mono. El micrófono solo está abierto entre `start()` y `stop()`.
final class Recorder: @unchecked Sendable {
    static let sampleRate: Double = 16_000

    let meter = LevelMeter()
    private let queue = DispatchQueue(label: "dictator.recorder")
    private let lock = NSLock()
    private var samples: [Float] = []
    private var engine: AVAudioEngine?
    private var active = false

    /// Abre el micrófono (en segundo plano). `onError` se llama en el hilo principal.
    func start(onError: @escaping @Sendable (String) -> Void) {
        lock.lock(); samples = []; active = true; lock.unlock()
        meter.reset()
        queue.async { [self] in
            guard isActive else { return }
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let inFormat = input.outputFormat(forBus: 0)
            guard inFormat.sampleRate > 0, inFormat.channelCount > 0,
                  let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate,
                                                channels: 1, interleaved: false),
                  let converter = AVAudioConverter(from: inFormat, to: outFormat) else {
                DispatchQueue.main.async { onError(L("No hay micrófono disponible")) }
                return
            }
            input.installTap(onBus: 0, bufferSize: 2048, format: inFormat) { [weak self] buffer, _ in
                self?.handle(buffer, converter: converter, outFormat: outFormat)
            }
            do {
                engine.prepare()
                try engine.start()
            } catch {
                input.removeTap(onBus: 0)
                DispatchQueue.main.async { onError(L("Error del micrófono: %@", error.localizedDescription)) }
                return
            }
            if isActive {
                self.engine = engine
            } else {               // se canceló mientras abríamos
                engine.stop()
                input.removeTap(onBus: 0)
            }
        }
    }

    /// Cierra el micrófono y devuelve el audio grabado.
    @discardableResult
    func stop() -> [Float] {
        lock.lock()
        active = false
        let out = samples
        samples = []
        lock.unlock()
        queue.async { [self] in
            if let engine {
                engine.stop()
                engine.inputNode.removeTap(onBus: 0)
                self.engine = nil
            }
        }
        return out
    }

    /// Copia de todo lo grabado hasta ahora (para transcribir mientras hablas).
    func snapshot() -> [Float] {
        lock.lock(); defer { lock.unlock() }
        return samples
    }

    private var isActive: Bool {
        lock.lock(); defer { lock.unlock() }
        return active
    }

    private func handle(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter, outFormat: AVAudioFormat) {
        let ratio = outFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 64)
        guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return }
        var fed = false
        var err: NSError?
        converter.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard err == nil, let ch = out.floatChannelData?[0], out.frameLength > 0 else { return }
        let chunk = Array(UnsafeBufferPointer(start: ch, count: Int(out.frameLength)))
        var sum: Float = 0
        for s in chunk { sum += s * s }
        let rms = (sum / Float(chunk.count)).squareRoot()
        meter.push(min(1, rms * 14))
        lock.lock()
        if active { samples.append(contentsOf: chunk) }
        lock.unlock()
    }
}

extension Array where Element == Float {
    var rms: Float {
        guard !isEmpty else { return 0 }
        var sum: Float = 0
        for s in self { sum += s * s }
        return (sum / Float(count)).squareRoot()
    }
}
