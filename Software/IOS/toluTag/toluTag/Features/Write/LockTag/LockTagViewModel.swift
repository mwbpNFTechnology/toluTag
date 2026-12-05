//
//  LockTagViewModel.swift
//  toluTag
//
//  Locks a tag's factory reset: pick who may still reset it (nobody, a PIN,
//  or this iPhone), confirm, then one tap claims the factory-reset credential
//  so nobody else can ever wipe the tag with DeleteAll.
//

import CoreNFC
import SwiftUI

@MainActor
@Observable
final class LockTagViewModel {

    enum Stage {
        case setup
        case run
    }

    struct Step: Identifiable {
        let id = UUID()
        let title: String
        let hint: String
    }

    var stage: Stage = .setup
    /// Changing the method asks for the confirmation again: it confirms
    /// what that method means.
    var method: FactoryResetLockMethod = .random {
        didSet { if method != oldValue { confirmed = false } }
    }
    var pinText = ""
    var pinVisible = false
    var confirmed = false

    let steps: [Step] = [
        Step(title: "Check the slot", hint: "is a factory-reset credential already set?"),
        Step(title: "Lock factory reset", hint: "claim it for your choice"),
        Step(title: "Verify", hint: "check the lock is in place")
    ]
    private(set) var currentStep = 0
    private(set) var running = false
    private(set) var failedStep = -1
    private(set) var runError: String?
    private(set) var outcome: FactoryResetLockOutcome?
    private(set) var uniqueId: String?

    private let runner = Se05xNfcRunner()

    var isNfcAvailable: Bool { NFCTagReaderSession.readingAvailable }
    var isComplete: Bool { outcome != nil }
    var pinAttempts: Int { Int(Se05x.pinMaxAttempts) }

    var canContinue: Bool {
        guard confirmed else { return false }
        return method != .pin || pinText.count == 6
    }

    var actionTitle: String {
        if isComplete { return "Done" }
        if running { return "Hold the tag…" }
        return "Scan to lock"
    }

    func state(for index: Int) -> StepState {
        if failedStep == index { return .error }
        if index < currentStep { return .done }
        if index == currentStep { return running ? .active : .pending }
        return .pending
    }

    func goToRun() {
        guard canContinue else { return }
        resetRun()
        stage = .run
    }

    func backToSetup() {
        stage = .setup
        resetRun()
    }

    func runLock() {
        guard !running, !isComplete else { return }
        let method = method
        let pinBytes = Array(pinText.utf8)
        resetRun()
        running = true

        Task {
            do {
                // Face ID before the NFC sheet, so the two prompts never overlap.
                let signer = method == .ecKey
                    ? try await DeviceKey.unlock(reason: "Lock this tag's factory reset to this iPhone")
                    : nil
                let (result, uid): (FactoryResetLockOutcome, String?) = try await runner.run(
                    alertMessage: "Hold the tag to lock its factory reset."
                ) { [weak self] tag in
                    let uid = try? await tag.readUniqueId()
                    let slot = Se05x.reservedFactoryReset
                    if try await tag.exists(objectId: slot) {
                        if let signer, try await tag.phoneKeySlot(slot, publicKey: signer.publicKey) == .thisPhone {
                            return (.alreadyThisPhone, uid)
                        }
                        let type = (try? await tag.readType(objectId: slot)) ?? "unknown type"
                        return (.alreadySet(type: type), uid)
                    }
                    self?.advance(to: 1)
                    switch method {
                    case .random: try await tag.lockFactoryResetForever()
                    case .pin: try await tag.lockFactoryReset(pin: pinBytes)
                    case .ecKey:
                        guard let signer else { throw Se05xError.noKey }
                        try await tag.lockFactoryReset(phoneKey: signer.publicKey)
                    }
                    self?.advance(to: 2)
                    guard try await tag.exists(objectId: slot) else {
                        throw Se05xError.apdu("verify lock", 0, 0)
                    }
                    return (.locked(method), uid)
                }
                running = false
                uniqueId = uid
                currentStep = steps.count
                outcome = result
            } catch {
                running = false
                failedStep = currentStep
                runError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func advance(to step: Int) {
        currentStep = max(currentStep, step)
    }

    private func resetRun() {
        currentStep = 0
        running = false
        failedStep = -1
        runError = nil
        outcome = nil
        uniqueId = nil
    }
}
