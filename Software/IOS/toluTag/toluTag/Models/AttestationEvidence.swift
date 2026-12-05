//
//  AttestationEvidence.swift
//  toluTag
//
//  What a scan collects for the authenticity check, before anything is
//  checked: the signed read and the certificate (from the tag, or the copy
//  saved for this chip). AttestationVerifier decides what it proves.
//

import Foundation

struct AttestationEvidence {
    var read: AttestedRead?
    /// Why the signed read failed, when it did.
    var readError: String?
    /// Why the object's own signed read failed, when a signed read of the
    /// chip stood in for it (so the origin can't be proven).
    var objectReadError: String?
    /// The certificate file: the tag's 0xF0000013, or the saved copy.
    var certificate: [UInt8]?
    var certificateFromSavedCopy = false
}
