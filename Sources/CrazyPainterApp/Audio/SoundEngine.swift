import AVFoundation
import CrazyPainterCore
import Foundation

/// Dual-mode procedural stereo audio engine using `AVAudioEngine`.
///
/// - **BBC Micro mode (`hiResAudio == false`):** Authentic SN76489-style 3 square-wave
///   channels + 15-bit LFSR noise.
/// - **2027 Hi-Res mode (`hiResAudio == true`):** Zero square waves — warm wooden marimba,
///   plucked upright bass, soft conga/shaker pulse, 1-pole low-pass filter, and stereo
///   room-ambience delay buffers.
///
/// Real-time thread safety: `lock` is acquired strictly once at the top of `render(...)`
/// to snapshot settings and drain `pendingSfx` into audio-thread-only `activeSfx`.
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
    public var hiResAudio: Bool = true
    public var sfxVolume: Float = 0.65
    public var musicVolume: Float = 0.35
    /// These bring the two displays' music to the same loudness on a Mac's own speakers, which play little of the
    /// Hi-Res bass: square waves sound far louder than the soft Hi-Res notes.
    private static let classicMusicGain = 0.50
    private static let hiResMusicGain = 1.8
    public var mood: MusicMood = .silent

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()

    // Queued from main thread, drained once per audio buffer
    private struct ActiveSfx {
        enum Kind {
            case tone(freq: Double, freqEnd: Double, harm: Double)
            case chord(freqs: [Double])
            case noise
            case thud(freq: Double, freqEnd: Double)
            case classicSquare(freq: Double, freqEnd: Double)
            case classicNoise
        }
        var kind: Kind
        var duration: Double
        var elapsed: Double = 0
        var gain: Double
        var pan: Double = 0.0 // -1..1
        var phaseA: Double = 0
        var phaseB: Double = 0
        var phaseC: Double = 0
        var delay: Double = 0
    }

    private var pendingSfx: [ActiveSfx] = []

    // Audio-thread-only state (zero locks inside the per-sample loop)
    private let sampleRate: Double = 44_100.0
    private var activeSfx: [ActiveSfx] = []
    private var phase0: Double = 0
    private var phase1: Double = 0
    private var phase2: Double = 0
    private var phaseSub: Double = 0
    private var lfsr: UInt16 = 0x4000
    private var noiseCounter: Double = 0

    // Hi-Res warm music sequencer state
    private var musicTickTimer: Double = 0
    private var musicStepIndex: Int = 0
    private var lastMood: MusicMood = .silent
    private var lpL: Double = 0
    private var lpR: Double = 0
    private var bassFreqCur: Double = 130.81
    private var leadFreqCur: Double = 261.63
    private var percPhase: Double = 0
    private var percNoiseState: UInt32 = 0x1357_9BDF
    private var percEnv: Double = 0

    // Pre-allocated stereo room delay lines (~45 ms L / ~67 ms R, zero heap allocations in render)
    private let delayLenL = 1984
    private let delayLenR = 2954
    private var delayBufL: [Double]
    private var delayBufR: [Double]
    private var delayIdxL: Int = 0
    private var delayIdxR: Int = 0

    // Classic BBC Micro arpeggio patterns (Hz)
    private static let normalBassNotes: [Double] = [130.81, 130.81, 164.81, 196.00, 146.83, 146.83, 174.61, 196.00]
    private static let normalLeadNotes: [Double] = [523.25, 659.25, 783.99, 659.25, 587.33, 698.46, 880.00, 783.99]
    private static let powerLeadNotes: [Double]  = [659.25, 783.99, 987.77, 1046.50, 987.77, 783.99, 880.00, 1046.50]
    private static let bonusNotes: [Double]      = [392.00, 493.88, 587.33, 783.99, 587.33, 493.88, 440.00, 523.25]

    // Warm lower-register Hi-Res marimba patterns (Hz)
    private static let warmBassNotes: [Double] = [
        65.41, 65.41, 82.41, 98.00, 73.42, 73.42, 87.31, 98.00,
        65.41, 98.00, 82.41, 73.42, 87.31, 98.00, 110.00, 98.00
    ]
    private static let warmLeadNotes: [Double] = [
        261.63, 329.63, 392.00, 329.63, 293.66, 349.23, 440.00, 392.00,
        329.63, 392.00, 440.00, 392.00, 349.23, 329.63, 293.66, 261.63
    ]
    private static let warmPowerLead: [Double] = [
        329.63, 392.00, 493.88, 523.25, 493.88, 392.00, 440.00, 523.25
    ]
    private static let warmBonusLead: [Double] = [
        293.66, 349.23, 440.00, 523.25, 440.00, 349.23, 329.63, 392.00
    ]

    public init() {
        self.delayBufL = [Double](repeating: 0, count: 1984)
        self.delayBufR = [Double](repeating: 0, count: 2954)
    }

    public func start() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self = self else { return noErr }
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard ablPointer.count >= 2,
                  let left = ablPointer[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = ablPointer[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            self.render(left: left, right: right, frameCount: Int(frameCount))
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
        mood = newMood
        lock.unlock()
    }

    public func handleEvents(_ events: [GameEvent]) {
        guard !events.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        guard sfxEnabled else { return }
        let useHiRes = hiResAudio

        for event in events {
            if useHiRes {
                enqueueHiResEvent(event)
            } else {
                enqueueClassicEvent(event)
            }
        }
    }

    private func queuePending(_ sfx: ActiveSfx) {
        if pendingSfx.count >= 16 {
            pendingSfx.removeFirst()
        }
        pendingSfx.append(sfx)
    }

    private func enqueueClassicEvent(_ event: GameEvent) {
        switch event {
        case .paintTick:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 460, freqEnd: 560), duration: 0.045, gain: 0.14))
        case .edgePainted:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 620, freqEnd: 780), duration: 0.06, gain: 0.18))
        case .cellFilled(let isStage2, _, _):
            let startFreq = isStage2 ? 523.25 : 440.0
            queuePending(ActiveSfx(kind: .classicSquare(freq: startFreq, freqEnd: startFreq * 1.5), duration: 0.18, gain: 0.30))
        case .commitmentBlocked:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 185, freqEnd: 140), duration: 0.09, gain: 0.22))
        case .powerModeStarted:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 330, freqEnd: 990), duration: 0.38, gain: 0.36))
        case .powerModeEnded:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 660, freqEnd: 330), duration: 0.22, gain: 0.24))
        case .enemyCaptured:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 440, freqEnd: 1320), duration: 0.24, gain: 0.36))
        case .jumpActivated:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 280, freqEnd: 880), duration: 0.18, gain: 0.30))
        case .lifeLost:
            queuePending(ActiveSfx(kind: .classicNoise, duration: 0.45, gain: 0.38))
            queuePending(ActiveSfx(kind: .classicSquare(freq: 360, freqEnd: 110), duration: 0.45, gain: 0.30))
        case .extraLife:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 523.25, freqEnd: 1046.5), duration: 0.35, gain: 0.34))
        case .stageCleared:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 523.25, freqEnd: 1046.5), duration: 0.45, gain: 0.36))
        case .bonusDrop:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 660, freqEnd: 440), duration: 0.14, gain: 0.24))
        case .bonusWon:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 523.25, freqEnd: 1174.66), duration: 0.45, gain: 0.36))
        case .bonusMissed:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 290, freqEnd: 130), duration: 0.32, gain: 0.28))
        case .gameOver:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 261.63, freqEnd: 98.0), duration: 0.65, gain: 0.35))
        case .gameStarted:
            queuePending(ActiveSfx(kind: .classicSquare(freq: 392.0, freqEnd: 784.0), duration: 0.25, gain: 0.28))
        }
    }

    private func enqueueHiResEvent(_ event: GameEvent) {
        switch event {
        case .paintTick:
            queuePending(ActiveSfx(kind: .tone(freq: 392.0, freqEnd: 440.0, harm: 0.18), duration: 0.055, gain: 0.14, pan: -0.15))
        case .edgePainted:
            queuePending(ActiveSfx(kind: .tone(freq: 523.25, freqEnd: 523.25, harm: 0.22), duration: 0.08, gain: 0.17, pan: -0.2))
            queuePending(ActiveSfx(kind: .tone(freq: 659.25, freqEnd: 659.25, harm: 0.22), duration: 0.10, gain: 0.17, pan: 0.2, delay: 0.045))
        case .cellFilled(let isStage2, _, _):
            let root = isStage2 ? 329.63 : 261.63
            queuePending(ActiveSfx(kind: .chord(freqs: [root, root * 1.25, root * 1.5]), duration: 0.34, gain: 0.28, pan: 0.0))
        case .commitmentBlocked:
            queuePending(ActiveSfx(kind: .thud(freq: 148.0, freqEnd: 88.0), duration: 0.13, gain: 0.24, pan: 0.0))
        case .powerModeStarted:
            queuePending(ActiveSfx(kind: .chord(freqs: [261.63, 329.63, 392.00]), duration: 0.42, gain: 0.24, pan: -0.25))
            queuePending(ActiveSfx(kind: .chord(freqs: [523.25, 659.25, 783.99]), duration: 0.46, gain: 0.26, pan: 0.25, delay: 0.10))
        case .powerModeEnded:
            queuePending(ActiveSfx(kind: .tone(freq: 523.25, freqEnd: 293.66, harm: 0.12), duration: 0.28, gain: 0.20, pan: 0.0))
        case .enemyCaptured:
            let notes = [440.0, 554.37, 659.25, 880.0]
            for (i, f) in notes.enumerated() {
                queuePending(ActiveSfx(kind: .tone(freq: f, freqEnd: f, harm: 0.26), duration: 0.18, gain: 0.22, pan: Double(i - 1) * 0.25, delay: Double(i) * 0.04))
            }
        case .jumpActivated:
            queuePending(ActiveSfx(kind: .tone(freq: 220.0, freqEnd: 620.0, harm: 0.14), duration: 0.20, gain: 0.26, pan: 0.0))
        case .lifeLost:
            queuePending(ActiveSfx(kind: .thud(freq: 155.0, freqEnd: 58.0), duration: 0.36, gain: 0.34, pan: 0.0))
            queuePending(ActiveSfx(kind: .tone(freq: 293.66, freqEnd: 146.83, harm: 0.16), duration: 0.52, gain: 0.24, pan: 0.0, delay: 0.06))
        case .extraLife:
            let notes = [392.00, 493.88, 587.33, 783.99]
            for (i, f) in notes.enumerated() {
                queuePending(ActiveSfx(kind: .tone(freq: f, freqEnd: f, harm: 0.20), duration: 0.28, gain: 0.24, pan: Double(i % 2 == 0 ? -1 : 1) * 0.25, delay: Double(i) * 0.07))
            }
        case .stageCleared:
            queuePending(ActiveSfx(kind: .chord(freqs: [261.63, 329.63, 392.00]), duration: 0.32, gain: 0.22, pan: -0.2))
            queuePending(ActiveSfx(kind: .chord(freqs: [392.00, 493.88, 587.33]), duration: 0.36, gain: 0.24, pan: 0.2, delay: 0.14))
            queuePending(ActiveSfx(kind: .chord(freqs: [523.25, 659.25, 783.99]), duration: 0.55, gain: 0.26, pan: 0.0, delay: 0.28))
        case .bonusDrop:
            queuePending(ActiveSfx(kind: .tone(freq: 620.0, freqEnd: 310.0, harm: 0.10), duration: 0.18, gain: 0.22, pan: 0.0))
        case .bonusWon:
            queuePending(ActiveSfx(kind: .chord(freqs: [392.00, 493.88, 587.33]), duration: 0.30, gain: 0.22, pan: -0.2))
            queuePending(ActiveSfx(kind: .chord(freqs: [523.25, 659.25, 783.99]), duration: 0.55, gain: 0.26, pan: 0.2, delay: 0.14))
        case .bonusMissed:
            queuePending(ActiveSfx(kind: .tone(freq: 293.66, freqEnd: 174.61, harm: 0.12), duration: 0.36, gain: 0.22, pan: 0.0))
        case .gameOver:
            queuePending(ActiveSfx(kind: .tone(freq: 293.66, freqEnd: 261.63, harm: 0.12), duration: 0.32, gain: 0.24, pan: -0.15))
            queuePending(ActiveSfx(kind: .tone(freq: 246.94, freqEnd: 196.00, harm: 0.12), duration: 0.58, gain: 0.26, pan: 0.15, delay: 0.28))
        case .gameStarted:
            queuePending(ActiveSfx(kind: .chord(freqs: [261.63, 329.63, 392.00]), duration: 0.35, gain: 0.25, pan: 0.0))
        }
    }

    // MARK: - Lock-Free Audio Render Loop

    private func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frameCount: Int) {
        // Single lock acquisition at top of buffer callback
        lock.lock()
        let curMood = mood
        let playMusic = musicEnabled && curMood != .silent
        let playSfx = sfxEnabled
        let useHiRes = hiResAudio
        let mVol = Double(musicVolume) * (useHiRes ? Self.hiResMusicGain : Self.classicMusicGain)
        let sVol = Double(sfxVolume)
        if !pendingSfx.isEmpty {
            activeSfx.append(contentsOf: pendingSfx)
            pendingSfx.removeAll(keepingCapacity: true)
            if activeSfx.count > 20 {
                activeSfx.removeFirst(activeSfx.count - 20)
            }
        }
        lock.unlock()

        if curMood != lastMood {
            lastMood = curMood
            musicTickTimer = 0
            musicStepIndex = 0
        }

        let dt = 1.0 / sampleRate
        let twoPi = Double.pi * 2.0

        for frame in 0..<frameCount {
            var mixL: Double = 0.0
            var mixR: Double = 0.0

            if playMusic {
                if useHiRes {
                    let stepDur: Double
                    let targetBass: Double
                    let targetLead: Double
                    let step = musicStepIndex

                    switch curMood {
                    case .silent:
                        stepDur = 0.2; targetBass = 0; targetLead = 0
                    case .title:
                        stepDur = 0.26
                        targetBass = Self.warmBassNotes[step % Self.warmBassNotes.count]
                        targetLead = Self.warmLeadNotes[step % Self.warmLeadNotes.count] * 0.5
                    case .normal:
                        stepDur = 0.19
                        targetBass = Self.warmBassNotes[step % Self.warmBassNotes.count]
                        targetLead = Self.warmLeadNotes[step % Self.warmLeadNotes.count]
                    case .powerMode:
                        stepDur = 0.125
                        targetBass = Self.warmBassNotes[step % Self.warmBassNotes.count] * 1.25
                        targetLead = Self.warmPowerLead[step % Self.warmPowerLead.count]
                    case .bonus:
                        stepDur = 0.165
                        targetBass = Self.warmBonusLead[step % Self.warmBonusLead.count] * 0.5
                        targetLead = Self.warmBonusLead[step % Self.warmBonusLead.count]
                    }

                    musicTickTimer += dt
                    if musicTickTimer >= stepDur {
                        musicTickTimer -= stepDur
                        musicStepIndex = (musicStepIndex + 1) % 64
                        bassFreqCur = targetBass
                        leadFreqCur = targetLead
                        percPhase = 0
                        percEnv = (musicStepIndex % 2 == 0) ? 1.0 : 0.45
                    } else if musicStepIndex == 0 && musicTickTimer < dt * 2 {
                        bassFreqCur = targetBass
                        leadFreqCur = targetLead
                    }

                    let p = musicTickTimer / stepDur
                    // Plucked upright bass envelope (smooth attack, warm decay)
                    let attack = min(1.0, musicTickTimer / 0.008)
                    let bassEnv = attack * exp(-p * 3.8)
                    phase0 += bassFreqCur * dt
                    if phase0 >= 1.0 { phase0 -= 1.0 }
                    let bass = (sin(twoPi * phase0) + 0.50 * sin(twoPi * phase0 * 2.0) * exp(-p * 3.0) + 0.30 * sin(twoPi * phase0 * 4.0) * exp(-p * 5.0)) * 0.19 * bassEnv

                    // Wooden marimba lead (fundamental + fast-decaying 4th harmonic)
                    let leadEnv = attack * exp(-p * 4.8)
                    phase1 += leadFreqCur * dt
                    if phase1 >= 1.0 { phase1 -= 1.0 }
                    let lead = (sin(twoPi * phase1) + 0.30 * sin(twoPi * phase1 * 2.0) * exp(-p * 3.0) + 0.28 * sin(twoPi * phase1 * 4.0) * exp(-p * 9.0)) * 0.27 * leadEnv

                    // Soft conga / shaker rhythm pulse
                    percEnv *= 0.9985
                    let percSample: Double
                    if musicStepIndex % 4 == 0 {
                        let cFreq = 115.0 + 75.0 * percEnv
                        percPhase += cFreq * dt
                        if percPhase >= 1.0 { percPhase -= 1.0 }
                        percSample = sin(twoPi * percPhase) * percEnv * 0.06
                    } else {
                        percNoiseState = percNoiseState &* 1_664_525 &+ 1_013_904_223
                        let wn = (Double(percNoiseState & 0xFFFF) / 32_768.0) - 1.0
                        percSample = wn * percEnv * 0.015
                    }

                    mixL += (bass * 0.95 + lead * 0.72 + percSample * 0.85) * mVol
                    mixR += (bass * 0.95 + lead * 1.05 + percSample * 0.55) * mVol
                } else {
                    // Authentic BBC Micro SN76489 square-wave arpeggio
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
                    let stepEnv = max(0.0, 1.0 - (musicTickTimer / stepDur) * 0.65)
                    var mono = 0.0
                    if bassFreq > 0 {
                        phase0 += bassFreq * dt
                        if phase0 >= 1.0 { phase0 -= 1.0 }
                        mono += (phase0 < 0.5 ? 1.0 : -1.0) * 0.18 * stepEnv * mVol
                    }
                    if leadFreq > 0 {
                        phase1 += leadFreq * dt
                        if phase1 >= 1.0 { phase1 -= 1.0 }
                        mono += (phase1 < 0.5 ? 1.0 : -1.0) * 0.12 * stepEnv * mVol
                    }
                    mixL += mono
                    mixR += mono
                }
            }

            // Active SFX voices
            if !activeSfx.isEmpty {
                for idx in stride(from: activeSfx.count - 1, through: 0, by: -1) {
                    if activeSfx[idx].delay > 0 {
                        activeSfx[idx].delay -= dt
                        continue
                    }
                    activeSfx[idx].elapsed += dt
                    if activeSfx[idx].elapsed >= activeSfx[idx].duration {
                        activeSfx.remove(at: idx)
                        continue
                    }
                    guard playSfx else { continue }

                    let progress = activeSfx[idx].elapsed / activeSfx[idx].duration
                    let pan = activeSfx[idx].pan
                    let gainL = sqrt(0.5 * (1.0 - pan)) * sVol
                    let gainR = sqrt(0.5 * (1.0 + pan)) * sVol
                    var sample = 0.0

                    switch activeSfx[idx].kind {
                    case .classicSquare(let f0, let f1):
                        let f = f0 + (f1 - f0) * progress
                        phase2 += f * dt
                        if phase2 >= 1.0 { phase2 -= 1.0 }
                        sample = (phase2 < 0.5 ? 1.0 : -1.0) * activeSfx[idx].gain * (1.0 - progress)
                        mixL += sample * sVol
                        mixR += sample * sVol
                        continue

                    case .classicNoise:
                        noiseCounter += 2400.0 * dt
                        if noiseCounter >= 1.0 {
                            noiseCounter -= 1.0
                            let bit = ((lfsr >> 0) ^ (lfsr >> 1)) & 1
                            lfsr = (lfsr >> 1) | (bit << 14)
                        }
                        sample = ((lfsr & 1) == 1 ? 1.0 : -1.0) * activeSfx[idx].gain * (1.0 - progress)
                        mixL += sample * sVol
                        mixR += sample * sVol
                        continue

                    case .tone(let f0, let f1, let harm):
                        let f = f0 + (f1 - f0) * progress
                        activeSfx[idx].phaseA += f * dt
                        if activeSfx[idx].phaseA >= 1.0 { activeSfx[idx].phaseA -= 1.0 }
                        let atk = min(1.0, activeSfx[idx].elapsed / 0.006)
                        let env = atk * exp(-progress * 3.6)
                        let ph = twoPi * activeSfx[idx].phaseA
                        sample = (sin(ph) + harm * sin(ph * 3.0) * exp(-progress * 7.0)) * activeSfx[idx].gain * env

                    case .chord(let freqs):
                        let atk = min(1.0, activeSfx[idx].elapsed / 0.008)
                        let env = atk * exp(-progress * 3.2)
                        var sum = 0.0
                        if freqs.count > 0 {
                            activeSfx[idx].phaseA += freqs[0] * dt
                            if activeSfx[idx].phaseA >= 1.0 { activeSfx[idx].phaseA -= 1.0 }
                            sum += sin(twoPi * activeSfx[idx].phaseA)
                        }
                        if freqs.count > 1 {
                            activeSfx[idx].phaseB += freqs[1] * dt
                            if activeSfx[idx].phaseB >= 1.0 { activeSfx[idx].phaseB -= 1.0 }
                            sum += sin(twoPi * activeSfx[idx].phaseB) * 0.85
                        }
                        if freqs.count > 2 {
                            activeSfx[idx].phaseC += freqs[2] * dt
                            if activeSfx[idx].phaseC >= 1.0 { activeSfx[idx].phaseC -= 1.0 }
                            sum += sin(twoPi * activeSfx[idx].phaseC) * 0.72
                        }
                        sample = (sum / max(1.0, Double(freqs.count))) * activeSfx[idx].gain * env * 1.4

                    case .thud(let f0, let f1):
                        let f = f0 + (f1 - f0) * progress
                        activeSfx[idx].phaseA += f * dt
                        if activeSfx[idx].phaseA >= 1.0 { activeSfx[idx].phaseA -= 1.0 }
                        let env = exp(-progress * 4.5)
                        sample = sin(twoPi * activeSfx[idx].phaseA) * activeSfx[idx].gain * env

                    case .noise:
                        percNoiseState = percNoiseState &* 1_664_525 &+ 1_013_904_223
                        let wn = (Double(percNoiseState & 0xFFFF) / 32_768.0) - 1.0
                        sample = wn * activeSfx[idx].gain * exp(-progress * 5.0)
                    }

                    mixL += sample * gainL
                    mixR += sample * gainR
                }
            }

            if useHiRes {
                // Gentle 1-pole low-pass warmth filter + subtle stereo room ambience
                lpL += 0.32 * (mixL - lpL)
                lpR += 0.32 * (mixR - lpR)

                let dL = delayBufL[delayIdxL]
                let dR = delayBufR[delayIdxR]
                delayBufL[delayIdxL] = lpL + dR * 0.22
                delayBufR[delayIdxR] = lpR + dL * 0.20
                delayIdxL = (delayIdxL + 1) % delayLenL
                delayIdxR = (delayIdxR + 1) % delayLenR

                let outL = lpL + dL * 0.16
                let outR = lpR + dR * 0.16
                left[frame] = Float(max(-0.88, min(0.88, outL)))
                right[frame] = Float(max(-0.88, min(0.88, outR)))
            } else {
                left[frame] = Float(max(-0.85, min(0.85, mixL)))
                right[frame] = Float(max(-0.85, min(0.85, mixR)))
            }
        }
    }
}
