//
//  Se05xError.swift
//  toluTag
//
//  Errors surfaced from the NFC / SE05x scan flow.
//

import Foundation

enum Se05xError: LocalizedError {
    case nfcUnavailable
    case notSupportedTag
    case apdu(String, UInt8, UInt8)
    case noKey
    /// The tag's ECKey-session key could not be read, so no session can be opened.
    case noSessionKey
    /// The card's receipt or a response MAC did not check out: someone is
    /// in between, or the tap broke mid-way.
    case secureChannelBroken
    /// The slot meant for this iPhone's key already holds a different key.
    case phoneKeySlotTaken
    case keySlotInUse
    /// A signed read or the attestation certificate came back in a shape
    /// that can't be checked.
    case attestationMalformed
    /// The iPhone couldn't produce a random secret.
    case randomUnavailable
    /// The tag turned the PIN down: it's wrong, or it has locked after too
    /// many wrong tries in a row.
    case pinRefused(UInt8, UInt8)

    var errorDescription: String? {
        switch self {
        case .nfcUnavailable:
            return "NFC is not available on this device."
        case .notSupportedTag:
            return "That isn't a supported tolu tag."
        case let .apdu(operation, sw1, sw2):
            return String(format: "%@ failed (SW=%02X%02X)", operation, sw1, sw2)
        case .noKey:
            return "No key found at this object id."
        case .noSessionKey:
            return "This tag can't open an encrypted session (its session key couldn't be read)."
        case .secureChannelBroken:
            return "The tag's answer didn't authenticate, so it was not trusted. Hold the tag still and try again."
        case .phoneKeySlotTaken:
            return "The phone key slot on this tag holds another iPhone's key. Choose another slot."
        case .keySlotInUse:
            return "That key object id is already used on this tag."
        case .attestationMalformed:
            return "The tag's signed answer couldn't be read."
        case .randomUnavailable:
            return "This iPhone couldn't make a random secret. Try again."
        case let .pinRefused(sw1, sw2):
            return String(format: "The tag refused this pin (SW=%02X%02X). Wrong pins count against its tries, and a pin locks for good after %ld in a row: check it before trying again.",
                          sw1, sw2, Int(Se05x.pinMaxAttempts))
        }
    }
}
