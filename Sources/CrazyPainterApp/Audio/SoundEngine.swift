import AVFoundation
import CrazyPainterCore
import Foundation

/// Clean-room procedural BBC Micro SN76489-style audio engine using AVAudioEngine.
/// Provides 3 square-wave channels + 1 15-bit LFSR noise channel, zero external audio assets.
public final class SoundEngine: @unchecked Sendable {
    public enum MusicMood: Equatable, Sendable {
        case silent
        case title
        case normal
        case powerMode
        case bonus
    }

    public var sfxEnabled: Bool = true
    public var musicEnabled: Bool = true
    public var sfxVolume: Float = 0.65
    public var musicVolume: Float = 0.35
    public var mood: MusicMood = .silent

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()

    // Synth state (protected by lock on audio render thread)
    private let sampleRate: Double = 44_100.0
    private var phase0: Double = 0
    private var phase1: Double = 0
    private var phase2: Double = 0
    private var lfsr: UInt16 = 0x4000
    private var noiseCounter: Double = 0

    // Music sequencer state
    private var musicTickTimer: Double = 0
    private var musicStepIndex: Int = 0

    // Active SFX tone/noise envelopes
    private struct ActiveSfx {
        var freq: Double
        var freqEnd: Double
        var duration: Double
        var elapsed: Double = 0
        var gain: Double
        var isNoise: Bool
    }
    private var activeSfx: [ActiveSfx] = []

    // BBC Micro style arpeggio patterns (Hz)
    private static let normalBassNotes: [Double] = [130.81, 130.81, 164.81, 196.00, 146.83, 146.83, 174.61, 196.00]
    private static let normalLeadNotes: [Double] = [523.25, 659.25, 783.99, 659.25, 587.33, 698.46, 880.00, 783.99]
    private static let powerLeadNotes: [Double]  = [659.25, 783.99, 987.77, 1046.50, 987.77, 783.99, 880.00, 1046.50]
    private static let bonusNotes: [Double]      = [392.00, 493.88, 587.33, 783.99, 587.33, 493.88, 440.00, 523.25]

    public init() {}

    public func start() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self = self else { return noErr }
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let buffer = ablPointer.first, let data = buffer.mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            self.render(into: data, frameCount: Int(frameCount))
            return noErr
        }
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
        } catch {
            // Audio unavailable (e.g. headless CI); silently ignore.
        }
    }

    public func stop() {
        engine.stop()
    }

    public func setMood(_ newMood: MusicMood) {
        lock.lock()
        if mood != newMood {
            mood = newMood
            musicTickTimer = 0
            musicStepIndex = 0
        }
        lock.unlock()
    }

    public func handleEvents(_ events: [GameEvent]) {
        guard !events.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        guard sfxEnabled else { return }

        for event in events {
            switch event {
            case .paintTick:
                enqueueSfx(freq: 460, freqEnd: 560, duration: 0.045, gain: 0.14, isNoise: false)
            case .edgePainted:
                enqueueSfx(freq: 620, freqEnd: 780, duration: 0.06, gain: 0.18, isNoise: false)
            case .cellFilled(let isStage2, _, _):
                let startFreq = isStage2 ? 523.25 : 440.0
                enqueueSfx(freq: startFreq, freqEnd: startFreq * 1.5, duration: 0.18, gain: 0.30, isNoise: false)
            case .commitmentBlocked:
                enqueueSfx(freq: 185, freqEnd: 140, duration: 0.09, gain: 0.22, isNoise: false)
            case .powerModeStarted:
                enqueueSfx(freq: 330, freqEnd: 990, duration: 0.38, gain: 0.36, isNoise: false)
            case .powerModeEnded:
                enqueueSfx(freq: 660, freqEnd: 330, duration: 0.22, gain: 0.24, isNoise: false)
            case .enemyCaptured:
                enqueueSfx(freq: 440, freqEnd: 1320, duration: 0.24, gain: 0.36, isNoise: false)
            case .jumpActivated:
                enqueueSfx(freq: 280, freqEnd: 880, duration: 0.18, gain: 0.30, isNoise: false)
            case .lifeLost:
                enqueueSfx(freq: 420, freqEnd: 90, duration: 0.45, gain: 0.38, isNoise: true)
                enqueueSfx(freq: 360, freqEnd: 110, duration: 0.45, gain: 0.30, isNoise: false)
            case .extraLife:
                enqueueSfx(freq: 523.25, freqEnd: 1046.5, duration: 0.35, gain: 0.34, isNoise: false)
            case .stageCleared:
                enqueueSfx(freq: 523.25, freqEnd: 1046.5, duration: 0.45, gain: 0.36, isNoise: false)
            case .bonusDrop:
                enqueueSfx(freq: 660, freqEnd: 440, duration: 0.14, gain: 0.24, isNoise: false)
            case .bonusWon:
                enqueueSfx(freq: 523.25, freqEnd: 1174.66, duration: 0.45, gain: 0.36, isNoise: false)
            case .bonusMissed:
                enqueueSfx(freq: 290, freqEnd: 130, duration: 0.32, gain: 0.28, isNoise: false)
            case .gameOver:
                enqueueSfx(freq: 261.63, freqEnd: 98.0, duration: 0.65, gain: 0.35, isNoise: false)
            case .gameStarted:
                enqueueSfx(freq: 392.0, freqEnd: 784.0, duration: 0.25, gain: 0.28, isNoise: false)
            }
        }
    }

    private func enqueueSfx(freq: Double, freqEnd: Double, duration: Double, gain: Double, isNoise: Bool) {
        if activeSfx.count >= 6 {
            activeSfx.removeFirst()
        }
        activeSfx.append(ActiveSfx(freq: freq, freqEnd: freqEnd, duration: duration, gain: gain, isNoise: isNoise))
    }

    private func render(into output: UnsafeMutablePointer<Float>, frameCount: Int) {
        lock.lock()
        let curMood = mood
        let playMusic = musicEnabled && curMood != .silent
        let playSfx = sfxEnabled
        let mVol = Double(musicVolume)
        let sVol = Double(sfxVolume)
        let dt = 1.0 / sampleRate

        for frame in 0..<frameCount {
            var mix: Double = 0.0

            // SN76489-style looping square-wave arpeggio music
            if playMusic {
                let stepDur: Double
                let bassFreq: Double
                let leadFreq: Double

                switch curMood {
                case .silent:
                    stepDur = 0.2; bassFreq = 0; leadFreq = 0
                case .title:
                    stepDur = 0.22
                    bassFreq = Self.normalBassNotes[musicStepIndex % Self.normalBassNotes.count]
                    leadFreq = Self.normalLeadNotes[musicStepIndex % Self.normalLeadNotes.count] * 0.5
                case .normal:
                    stepDur = 0.16
                    bassFreq = Self.normalBassNotes[musicStepIndex % Self.normalBassNotes.count]
                    leadFreq = Self.normalLeadNotes[musicStepIndex % Self.normalLeadNotes.count]
                case .powerMode:
                    stepDur = 0.105
                    bassFreq = Self.normalBassNotes[musicStepIndex % Self.normalBassNotes.count] * 1.25
                    leadFreq = Self.powerLeadNotes[musicStepIndex % Self.powerLeadNotes.count]
                case .bonus:
                    stepDur = 0.14
                    bassFreq = Self.bonusNotes[musicStepIndex % Self.bonusNotes.count] * 0.5
                    leadFreq = Self.bonusNotes[musicStepIndex % Self.bonusNotes.count]
                }

                musicTickTimer += dt
                if musicTickTimer >= stepDur {
                    musicTickTimer -= stepDur
                    musicStepIndex = (musicStepIndex + 1) % 64
                }

                // Short staccato envelope per step so square waves breathe cleanly
                let stepEnv = max(0.0, 1.0 - (musicTickTimer / stepDur) * 0.65)
                if bassFreq > 0 {
                    phase0 += bassFreq * dt
                    if phase0 >= 1.0 { phase0 -= 1.0 }
                    let sq0 = phase0 < 0.5 ? 1.0 : -1.0
                    mix += sq0 * 0.18 * stepEnv * mVol
                }
                if leadFreq > 0 {
                    phase1 += leadFreq * dt
                    if phase1 >= 1.0 { phase1 -= 1.0 }
                    let sq1 = phase1 < 0.5 ? 1.0 : -1.0
                    mix += sq1 * 0.12 * stepEnv * mVol
                }
            }

            // Active SFX voices
            if !activeSfx.isEmpty {
                var sfxSample = 0.0
                for idx in stride(from: activeSfx.count - 1, through: 0, by: -1) {
                    activeSfx[idx].elapsed += dt
                    if activeSfx[idx].elapsed >= activeSfx[idx].duration {
                        activeSfx.remove(at: idx)
                        continue
                    }
                    let sfx = activeSfx[idx]
                    let progress = sfx.elapsed / sfx.duration
                    let env = 1.0 - progress
                    if playSfx {
                        if sfx.isNoise {
                            noiseCounter += 2400.0 * dt
                            if noiseCounter >= 1.0 {
                                noiseCounter -= 1.0
                                let bit = ((lfsr >> 0) ^ (lfsr >> 1)) & 1
                                lfsr = (lfsr >> 1) | (bit << 14)
                            }
                            let n = (lfsr & 1) == 1 ? 1.0 : -1.0
                            sfxSample += n * sfx.gain * env * sVol
                        } else {
                            let f = sfx.freq + (sfx.freqEnd - sfx.freq) * progress
                            phase2 += f * dt
                            if phase2 >= 1.0 { phase2 -= 1.0 }
                            let sq = phase2 < 0.5 ? 1.0 : -1.0
                            sfxSample += sq * sfx.gain * env * sVol
                        }
                    }
                }
                mix += sfxSample
            }

            // Soft clip
            output[frame] = Float(max(-0.85, min(0.85, mix)))
        }
        lock.unlock()
    }
}
