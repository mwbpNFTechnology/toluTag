//
//  FactoryResetViewModel.swift
//  toluTag
//
//  Delete all (factory reset): open a session with the tag's factory-reset
//  credential — its PIN, or this iPhone's key — and erase every key and file.
//  DeleteAll erases that credential and NXP's certificate too, so the same
//  tap writes the certificate back and, if asked, locks the reset again.
//

import CoreNFC
import SwiftUI

@MainActor
@Observable
final class FactoryResetViewModel {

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
    var method: ProtectionMethod = .pin
    var pinText = ""
    var pinVisible = false
    /// Claim the factory reset again right after, with the same PIN or this
    /// iPhone's key, so nobody else can take it while it's free.
    var lockAgain = true
    var confirmed = false

    private(set) var currentStep = 0
    private(set) var running = false
    private(set) var failedStep = -1
    private(set) var runError: String?
    private(set) var outcome: FactoryResetOutcome?
    private(set) var uniqueId: String?
    private(set) var recordsRemoved = 0

    private let runner = Se05xNfcRunner()

    var isNfcAvailable: Bool { NFCTagReaderSession.readingAvailable }
    var isComplete: Bool { outcome != nil }

    var steps: [Step] {
        var steps = [
            Step(title: "Authenticate", hint: method == .pin
                 ? "open a session with the factory-reset pin"
                 : "face id, then this iphone's encrypted session"),
            Step(title: "Delete all", hint: "erase every key and file"),
            Step(title: "Restore certificate", hint: "write nxp's certificate back")
        ]
        if lockAgain {
            steps.append(Step(title: "Lock again", hint: method == .pin
                              ? "claim the factory reset with the same pin"
                              : "claim the factory reset for this iphone"))
        }
        return steps
    }

    var canContinue: Bool {
        guard confirmed else { return false }
        return method != .pin || pinText.count == 6
    }

    var actionTitle: String {
        if isComplete { return "Done" }
        if running { return "Hold the tag…" }
        return "Scan to delete all"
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

    func runReset() {
        guard !running, !isComplete else { return }
        let method = method
        let pinBytes = Array(pinText.utf8)
        let lockAgain = lockAgain
        resetRun()
        running = true

        Task {
            do {
                // Face ID before the NFC sheet, so the two prompts never overlap.
                let signer = method == .ecKey
                    ? try await DeviceKey.unlock(reason: "Unlock this iPhone's key to delete everything on the tag")
                    : nil
                let (result, uid): (FactoryResetOutcome, String?) = try await runner.run(
                    alertMessage: "Hold the tag to delete everything on it."
                ) { [weak self] tag in
                    let uid = try? await tag.readUniqueId()
                    let slot = Se05x.reservedFactoryReset
                    guard try await tag.exists(objectId: slot) else { return (.noCredential, uid) }

                    // DeleteAll erases NXP's certificate too: keep what the tag
                    // holds, or this iPhone's saved copy, to write back after.
                    let onTag = try? await tag.readAttestationCertificate()
                    let certificate = onTag.flatMap { $0.isEmpty ? nil : $0 }
                        ?? AttestationCertStore.certificate(forUniqueId: uid)

                    switch method {
                    case .pin:
                        try await tag.openUserIdSession(userObjectId: slot, pin: pinBytes)
                    case .ecKey:
                        guard let signer else { throw Se05xError.noKey }
                        try await tag.openECKeySession(authObjectId: slot, signer: signer)
                    }
                    self?.advance(to: 1)

                    try await tag.deleteAll()
                    guard !(try await tag.exists(objectId: slot)) else {
                        throw Se05xError.apdu("delete all", 0, 0)
                    }
                    self?.advance(to: 2)

                    var restored = false
                    if let certificate {
                        restored = (try? await tag.writeBinaryInSlices(objectId: Se05x.attestationCertificate,
                                                                       bytes: certificate)) != nil
                    }

                    var lockedAgain = false
                    if lockAgain {
                        self?.advance(to: 3)
                        switch method {
                        case .pin:
                            try await tag.lockFactoryReset(pin: pinBytes)
                        case .ecKey:
                            guard let signer else { throw Se05xError.noKey }
                            try await tag.lockFactoryReset(phoneKey: signer.publicKey)
                        }
                        lockedAgain = try await tag.exists(objectId: slot)
                    }
                    return (.reset(certificateRestored: restored, lockedAgain: lockedAgain), uid)
                }
                running = false
                uniqueId = uid
                switch result {
                case .reset:
                    recordsRemoved = removeRecords(forUniqueId: uid)
                    currentStep = steps.count
                case .noCredential:
                    failedStep = 0
                }
                outcome = result
            } catch {
                running = false
                failedStep = currentStep
                runError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    /// The tag's keys are gone, so their saved records are too.
    private func removeRecords(forUniqueId uid: String?) -> Int {
        guard let tag = CardUid.normalize(uid) else { return 0 }
        let stale = KeyStore.shared.all().filter { CardUid.normalize($0.uniqueId) == tag }
        stale.forEach { KeyStore.shared.remove($0.id) }
        return stale.count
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
        recordsRemoved = 0
    }
}
