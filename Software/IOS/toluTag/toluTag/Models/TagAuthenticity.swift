//
//  TagAuthenticity.swift
//  toluTag
//
//  The result of the authenticity check. It fails closed: a new value counts
//  as not verified, and the signed fields are only filled once the chip's
//  signature and NXP's certificate chain have both checked out.
//

import Foundation

struct TagAuthenticity {
    /// Nil once everything checked out; otherwise why it didn't.
    var failureReason: String? = "not checked"

    /// The chip's unique id, from the signed answer.
    var uniqueId: String?
    /// The object the signed answer covers (8 hex digits).
    var signedObjectId: String?
    /// That object's origin, from the signed attributes.
    var origin: Origin?
    /// Why the chip checked out but the object's origin isn't proven.
    var originNote: String?
    /// Whether the signed public key equals the one read in the clear; nil
    /// when the signed answer didn't include it.
    var publicKeyMatches: Bool?

    var certificateSubject: String?
    var certificateIssuer: String?
    /// The leaf certificate as PEM, to share when the check needs a look.
    var certificatePEM: String?
    var certificateFromSavedCopy = false
    /// True when this scan saved the certificate for later scans.
    var certificateSaved = false

    var isVerified: Bool { failureReason == nil }
}
