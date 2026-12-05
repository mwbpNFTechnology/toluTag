//
//  DeleteViewModel.swift
//  toluTag
//
//  Two-stage delete: choose an object (type an id, or pick one of your saved
//  records behind Face ID) and confirm, then run the delete + verify.
//

import CoreNFC
import SwiftUI

@MainActor
@Observable
final class DeleteViewModel {

    enum Stage {
        case setup
        case run
    }

    struct Step: Identifiable {
        let id = UUID()
        let title: String
        let hint: String
    }

    struct Option: Identifiable {
        let id = UUID()
        let label: String
        let objectID: String
        let kind: String   // "key" or "string"
        var pinObjectID: String? = nil
        var pin: String? = nil
        var phoneKeyObjectID: String? = nil
    }

    var stage: Stage = .setup

    // Setup
    var objectIdText: String = ""
    var confirmed: Bool = false
    var setupError: String?

    // Optional protection — needed when the object's policy binds delete to
    // a UserID (a pin-protected key) or to this iPhone's key (an ECKey-bound
    // key). The session is opened before the delete so the card authorises it.
    var protectOn: Bool = false
    var method: ProtectionMethod = .pin
    var userObjectIdText: String = ""
    var pinText: String = ""
    var pinVisible: Bool = false
    var phoneKeyObjectIdText: String = ""

    var pinOn: Bool { protectOn && method == .pin }
    var ecKeyOn: Bool { protectOn && method == .ecKey }

    // Picker
    var pickerPresented = false
    private(set) var options: [Option] = []
    private(set) var unlocking = false

    // Run
    let steps: [Step] = [
        Step(title: "Delete object", hint: "remove it from the tag"),
        Step(title: "Verify removed", hint: "check it's gone")
    ]
    private(set) var currentStep: Int = 0
    private(set) var running: Bool = false
    private(set) var failedStep: Int = -1
    private(set) var runError: String?

    private let runner = Se05xNfcRunner()

    var isNfcAvailable: Bool { NFCTagReaderSession.readingAvailable }
    var isComplete: Bool { currentStep >= steps.count }
    var canContinue: Bool {
        guard objectIdText.count == 8, confirmed else { return false }
        if pinOn {
            return userObjectIdText.count == 8 && pinText.count == 6 && userObjectIdText != objectIdText
        }
        if ecKeyOn {
            return phoneKeyObjectIdText.count == 8 && phoneKeyObjectIdText != objectIdText
        }
        return true
    }

    var actionTitle: String {
        if isComplete { return "Done" }
        if running { return "Hold the tag…" }
        return "Scan to delete"
    }

    func state(for index: Int) -> StepState {
        if failedStep == index { return .error }
        if index < currentStep { return .done }
        if index == currentStep { return running ? .active : .pending }
        return .pending
    }

    private var didPrefill = false

    /// Seed the flow from a saved record's "delete" button: fill the id, mark it
    /// confirmed, and jump straight to the scan step. When the record carries a
    /// PIN/UserID or this iPhone's key slot, those are filled too so the
    /// session can authorise the delete.
    func prefill(objectID: String, pinObjectID: String? = nil, pin: String? = nil,
                 phoneKeyObjectID: String? = nil) {
        guard !didPrefill else { return }
        didPrefill = true
        objectIdText = objectID
        applyProtection(pinObjectID: pinObjectID, pin: pin, phoneKeyObjectID: phoneKeyObjectID)
        confirmed = true
        resetRun()
        stage = .run
    }

    /// Fills the protection fields from a record: this iPhone's key wins over
    /// a PIN, as in scan; neither turns protection off.
    private func applyProtection(pinObjectID: String?, pin: String?, phoneKeyObjectID: String?) {
        userObjectIdText = ""
        pinText = ""
        phoneKeyObjectIdText = ""
        if let phoneKeyObjectID {
            protectOn = true
            method = .ecKey
            phoneKeyObjectIdText = phoneKeyObjectID
        } else if let pinObjectID, let pin, !pin.isEmpty {
            protectOn = true
            method = .pin
            userObjectIdText = pinObjectID
            pinText = pin
        } else {
            protectOn = false
        }
    }

    // MARK: - Picker (Face ID gated)

    func openPicker() {
        guard !unlocking else { return }
        unlocking = true
        KeyStore.shared.authenticate(reason: "Unlock to pick a record") { [weak self] success in
            Task { @MainActor in
                guard let self else { return }
                self.unlocking = false
                guard success else { return }
                self.options = KeyStore.shared.all().map {
                    Option(label: $0.label, objectID: $0.keyObjectID, kind: "key",
                           pinObjectID: $0.pinObjectID, pin: $0.pin, phoneKeyObjectID: $0.phoneKeyObjectID)
                } + KeyStore.shared.allStrings().map {
                    Option(label: $0.label, objectID: $0.objectID, kind: "string")
                }
                self.pickerPresented = true
            }
        }
    }

    func select(_ option: Option) {
        objectIdText = option.objectID
        applyProtection(pinObjectID: option.pinObjectID, pin: option.pin,
                        phoneKeyObjectID: option.phoneKeyObjectID)
        pickerPresented = false
    }

    // MARK: - Stage navigation

    func goToRun() {
        guard objectIdText.count == 8 else { setupError = "object id must be 8 hex digits"; return }
        if pinOn {
            guard userObjectIdText.count == 8 else { setupError = "pin object id must be 8 hex digits"; return }
            guard pinText.count == 6 else { setupError = "pin must be 6 digits"; return }
            guard userObjectIdText != objectIdText else {
                setupError = "the pin object id must differ from the object id"; return
            }
        }
        if ecKeyOn {
            guard phoneKeyObjectIdText.count == 8 else { setupError = "phone key object id must be 8 hex digits"; return }
            guard phoneKeyObjectIdText != objectIdText else {
                setupError = "the phone key object id must differ from the object id"; return
            }
        }
        guard confirmed else { setupError = "confirm this is irreversible"; return }
        setupError = nil
        resetRun()
        stage = .run
    }

    func backToSetup() {
        stage = .setup
        resetRun()
    }

    // MARK: - Run

    func runCurrentStep() {
        guard !running, !isComplete else { return }
        guard let key = ObjectId.parse(objectIdText) else { runError = "invalid object id"; return }
        let user = pinOn ? ObjectId.parse(userObjectIdText) : nil
        let pinBytes = pinOn ? Array(pinText.utf8) : nil
        let phoneKeySlot = ecKeyOn ? ObjectId.parse(phoneKeyObjectIdText) : nil
        let useECKey = ecKeyOn
        let authMethod = protectOn ? self.method : nil
        running = true
        runError = nil
        failedStep = -1

        Task {
            do {
                // Face ID before the NFC sheet, so the two prompts never overlap.
                let signer = useECKey ? try await DeviceKey.unlock(reason: "Unlock this iPhone's key to delete") : nil
                let outcome: DeleteOutcome = try await runner.run(alertMessage: "Hold the tag to delete.") { tag in
                    if !(try await tag.exists(objectId: key.bytes)) { return .notFound }
                    if let user, let pinBytes {
                        try await tag.openUserIdSession(userObjectId: user.bytes, pin: pinBytes)
                    } else if let phoneKeySlot, let signer {
                        try await tag.openECKeySession(authObjectId: phoneKeySlot.bytes, signer: signer)
                    }
                    let deleted = try await tag.deleteObject(objectId: key.bytes)
                    if !deleted { return .blocked }
                    let stillThere = (try? await tag.exists(objectId: key.bytes)) ?? false
                    return stillThere ? .blocked : .deleted
                }
                running = false
                switch outcome {
                case .deleted:
                    currentStep = 2
                    removeFromStore(objectHex: key.hex)
                case .blocked:
                    failedStep = 0
                    runError = Self.refusal(for: authMethod)
                case .notFound:
                    failedStep = 0
                    runError = "no object with that id exists on the tag."
                }
            } catch {
                running = false
                failedStep = currentStep
                runError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    /// Why the card may have refused, for the way the delete was authorised.
    private static func refusal(for method: ProtectionMethod?) -> String {
        switch method {
        case .pin:
            "delete refused — check the pin and pin object id, or the object may be deletion-protected."
        case .ecKey:
            "delete refused — the object isn't bound to this iphone's key, or it was created without \"allow delete\"."
        case nil:
            "delete refused — the object is deletion-protected, or it needs a pin or this iphone's key (turn on \"protect\")."
        }
    }

    private func removeFromStore(objectHex: String) {
        for record in KeyStore.shared.all() where record.keyObjectID.uppercased() == objectHex {
            KeyStore.shared.remove(record.id)
        }
        for record in KeyStore.shared.allStrings() where record.objectID.uppercased() == objectHex {
            KeyStore.shared.removeString(record.id)
        }
    }

    private func resetRun() {
        currentStep = 0
        running = false
        failedStep = -1
        runError = nil
    }
}
