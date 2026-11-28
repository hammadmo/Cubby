import CoreAudio
import CoreMediaIO
import Foundation

/// Tells Cubby when any app starts using a microphone or camera. While Cubby
/// holds a list, macOS hides the capsule naming that app (probe 6), so Cubby
/// shows every app once. Uses property listeners, never polling.
final class CaptureMonitor {
    /// Called on the main thread when capture goes from off to on.
    var onStart: (() -> Void)?
    /// Called on the main thread when every microphone and camera is off again.
    var onStop: (() -> Void)?
    private(set) var isCapturing = false
    private var audioDevices: [AudioObjectID] = []
    private var cameraDevices: [CMIOObjectID] = []
    private let queue = DispatchQueue.main

    func start() {
        watchAudioDeviceList()
        watchCameraDeviceList()
        rewatchAudioDevices()
        rewatchCameraDevices()
        isCapturing = Self.anyRunning(audio: audioDevices, cameras: cameraDevices)
    }

    private func changed() {
        let now = Self.anyRunning(audio: audioDevices, cameras: cameraDevices)
        if now && !isCapturing { onStart?() }
        if !now && isCapturing { onStop?() }
        isCapturing = now
    }

    // MARK: Microphones

    private var runningAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    private func watchAudioDeviceList() {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.rewatchAudioDevices() }
        }
    }

    private func rewatchAudioDevices() {
        let inputs = Self.audioInputDevices().filter { !audioDevices.contains($0) }
        for device in inputs {
            AudioObjectAddPropertyListenerBlock(device, &runningAddress, queue) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.changed() }
            }
        }
        audioDevices += inputs
    }

    nonisolated private static func audioInputDevices() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devices) == noErr else { return [] }
        return devices.filter { device in
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                                     mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var streamSize: UInt32 = 0
            return AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &streamSize) == noErr && streamSize > 0
        }
    }

    // MARK: Cameras

    private func watchCameraDeviceList() {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &address, queue) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.rewatchCameraDevices() }
        }
    }

    private func rewatchCameraDevices() {
        let cameras = Self.cameraDevicesNow().filter { !cameraDevices.contains($0) }
        for camera in cameras {
            var address = Self.cameraRunningAddress
            CMIOObjectAddPropertyListenerBlock(camera, &address, queue) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.changed() }
            }
        }
        cameraDevices += cameras
    }

    nonisolated private static let cameraRunningAddress = CMIOObjectPropertyAddress(
        mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
        mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
        mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))

    nonisolated private static func cameraDevicesNow() -> [CMIOObjectID] {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == 0 else { return [] }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &devices) == 0 else { return [] }
        return devices
    }

    // MARK: State

    nonisolated private static func anyRunning(audio: [AudioObjectID], cameras: [CMIOObjectID]) -> Bool {
        for device in audio {
            var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                     mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var running: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr, running != 0 { return true }
        }
        for camera in cameras {
            var address = cameraRunningAddress
            var running: UInt32 = 0
            var used: UInt32 = 0
            if CMIOObjectGetPropertyData(camera, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &running) == 0, running != 0 { return true }
        }
        return false
    }
}
