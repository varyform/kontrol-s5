import AudioToolbox
import CoreAudio
import Foundation
import os
import S5Kit

private let log = Logger(subsystem: "info.varyform.kontrols5", category: "audio")

/// Listens to everything the Mac plays (djay included, whichever device it
/// plays to) through a Core Audio process tap, for the visualizer. macOS asks
/// once for permission to record system audio. Runs only while started.
@available(macOS 14.2, *)
final class SystemAudio {
    let analyzer = AudioAnalyzer()
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "info.varyform.kontrols5.audio", qos: .userInteractive)

    struct Failure: Error, CustomStringConvertible {
        let step: String
        let status: OSStatus
        var description: String { "\(step) failed (\(status))" }
    }

    private func check(_ status: OSStatus, _ step: String) throws {
        guard status == noErr else { throw Failure(step: step, status: status) }
    }

    var isRunning: Bool { proc != nil }

    func start() throws {
        guard proc == nil else { return }
        do {
            try open()
            log.notice("system audio on")
        } catch {
            stop()
            log.error("system audio: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    private func open() throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.name = "Kontrol S5 Bridge visualizer"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tap), "creating the tap")

        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), "reading the tap format")

        // A private aggregate device that only holds the tap.
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Kontrol S5 Bridge Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                                kAudioSubTapDriftCompensationKey: true]],
        ]
        try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device), "creating the tap device")

        let analyzer = self.analyzer
        let rate = format.mSampleRate
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            if buffers.count >= 2, buffers[0].mNumberChannels == 1,
               let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
               let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) {
                let frames = Int(buffers[0].mDataByteSize) / MemoryLayout<Float>.size
                analyzer.feed(left: l, right: r, frames: frames, sampleRate: rate)
            } else if let first = buffers.first, let data = first.mData?.assumingMemoryBound(to: Float.self) {
                let channels = Int(max(1, first.mNumberChannels))
                let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / channels
                analyzer.feed(data, frames: frames, channels: channels, sampleRate: rate)
            }
        }, "adding the audio callback")
        try check(AudioDeviceStart(device, proc), "starting the tap")
    }

    func stop() {
        if let proc {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
            self.proc = nil
        }
        if device != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(device)
            device = AudioObjectID(kAudioObjectUnknown)
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = AudioObjectID(kAudioObjectUnknown)
        }
    }

    deinit { stop() }
}
