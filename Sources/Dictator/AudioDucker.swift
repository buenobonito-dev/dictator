import CoreAudio
import Foundation

/// Silencia la salida de audio del Mac mientras grabas (para que la música no se cuele en el dictado)
/// y la deja como estaba al terminar.
final class AudioDucker {
    static let shared = AudioDucker()
    private var mutedDevice: AudioDeviceID?

    private func defaultOutput() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        let st = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return st == noErr && id != 0 ? id : nil
    }

    private func muteAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private func isMuted(_ dev: AudioDeviceID) -> Bool? {
        var addr = muteAddress()
        guard AudioObjectHasProperty(dev, &addr) else { return nil }
        var v: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &v) == noErr ? v != 0 : nil
    }

    private func setMuted(_ dev: AudioDeviceID, _ on: Bool) {
        var addr = muteAddress()
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(dev, &addr, &settable) == noErr, settable.boolValue else { return }
        var v: UInt32 = on ? 1 : 0
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v)
    }

    /// Silencia (si no lo estaba ya). Recuerda qué silenció para deshacerlo solo eso.
    func duck() {
        guard mutedDevice == nil, let dev = defaultOutput(), isMuted(dev) == false else { return }
        setMuted(dev, true)
        mutedDevice = dev
    }

    func restore() {
        guard let dev = mutedDevice else { return }
        setMuted(dev, false)
        mutedDevice = nil
    }
}
