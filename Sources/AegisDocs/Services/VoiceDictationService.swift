import AVFoundation
import Foundation
import Observation
import Speech

/// Noura-inspired Local On-Device Voice Dictation using Apple's native SFSpeechRecognizer + AVAudioEngine.
@Observable
@MainActor
final class VoiceDictationService {
    var isRecording: Bool = false
    var liveTranscript: String = ""
    var errorMessage: String?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer()

    func toggleRecording(onCommitChunk: @escaping (String) -> Void) {
        if isRecording {
            stopRecording(commitUsing: onCommitChunk)
        } else {
            startRecording(onCommitChunk: onCommitChunk)
        }
    }

    private func startRecording(onCommitChunk: @escaping (String) -> Void) {
        errorMessage = nil
        liveTranscript = ""

        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard authStatus == .authorized else {
                    self.errorMessage = "Speech recognition permission denied. Enable it in System Settings → Privacy & Security."
                    return
                }
                self.beginAudioSession(onCommitChunk: onCommitChunk)
            }
        }
    }

    private func beginAudioSession(onCommitChunk: @escaping (String) -> Void) {
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "On-device speech recognizer is currently unavailable."
            return
        }

        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            errorMessage = "Microphone error: \(error.localizedDescription)"
            return
        }

        self.audioEngine = engine
        self.recognitionRequest = request
        self.isRecording = true

        self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    self.liveTranscript = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.stopRecording(commitUsing: onCommitChunk)
                    }
                }
                if error != nil, self.isRecording {
                    self.stopRecording(commitUsing: onCommitChunk)
                }
            }
        }
    }

    func stopRecording(commitUsing onCommitChunk: ((String) -> Void)? = nil) {
        let captured = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
        liveTranscript = ""

        if !captured.isEmpty {
            onCommitChunk?(captured)
        }
    }
}
