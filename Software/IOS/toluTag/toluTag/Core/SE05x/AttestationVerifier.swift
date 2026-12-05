//
//  AttestationVerifier.swift
//  toluTag
//
//  Decides what a scan's signed read proves. In order: the certificate must
//  chain to an NXP root, the answer must be signed by that certificate's key,
//  and the answer must cover the object we asked for. Only then are the
//  unique id, origin and public key taken from it. An emulated tag fails the
//  first or second step: it has no NXP certificate of its own, and it can't
//  sign with a real chip's key.
//

import Foundation

enum AttestationVerifier {
    /// - Parameters:
    ///   - requestedObjectId: the object the scan was for (8 hex digits), or
    ///     nil for a card-only scan.
    ///   - plainPublicKey: the public key read in the clear ("0x…"), to check
    ///     against the signed one.
    static func verify(_ evidence: AttestationEvidence, requestedObjectId: String?,
                       plainPublicKey: String?) async -> TagAuthenticity {
        var result = TagAuthenticity()
        result.certificateFromSavedCopy = evidence.certificateFromSavedCopy

        guard let read = evidence.read else {
            let detail = evidence.readError.map { " (\($0))" } ?? ""
            result.failureReason = "the tag didn't answer the signed read\(detail)."
            return result
        }
        let certificates = CertificateChain.split(evidence.certificate ?? [])
        guard let leaf = certificates.first else {
            result.failureReason = "the chip's NXP certificate (0xF0000013) couldn't be read, "
                + "and there's no saved copy for this chip."
            return result
        }
        result.certificatePEM = CertificateChain.pem(leaf)
        result.certificateIssuer = CertificateChain.issuerCommonName(leaf)

        let chain = await CertificateChain.evaluate(leaf: leaf, extra: Array(certificates.dropFirst()))
        result.certificateSubject = chain.subject
        guard let key = chain.key else {
            result.failureReason = "the certificate doesn't chain to an NXP root: \(chain.error ?? "unknown reason")."
            return result
        }
        guard read.isSigned(by: key) else {
            result.failureReason = "the answer isn't signed by the key in the chip's NXP certificate."
            return result
        }
        let attestedObject = Hex.string(read.attestedObjectId).uppercased()
        guard read.attestedObjectId == read.requestedObjectId else {
            result.failureReason = "the signed answer covers another object (0x\(attestedObject))."
            return result
        }

        var origin: Origin?
        var publicKeyMatches: Bool?
        if attestedObject == requestedObjectId?.uppercased() {
            origin = ObjectAttributes.parse(read.attributes)?.origin
            if let value = read.value, let plain = plainPublicKey.flatMap(Hex.bytes), !plain.isEmpty {
                publicKeyMatches = contains(value, plain)
                if publicKeyMatches == false {
                    result.failureReason = "the public key read in the clear differs from the signed one."
                    return result
                }
            }
        }

        // Everything checked out: only now take the signed facts.
        result.uniqueId = CardUid.string(fromBytes: read.chipId)
        result.signedObjectId = attestedObject
        result.origin = origin
        result.publicKeyMatches = publicKeyMatches
        if requestedObjectId != nil, origin == nil {
            let why = evidence.objectReadError.map { "its signed read failed (\($0))" }
                ?? "the signed answer covers the chip, not this object"
            result.originNote = "the object's origin isn't proven: \(why)."
        }
        result.failureReason = nil
        return result
    }

    /// True when `needle` appears in `haystack` (the signed value may wrap
    /// the bare point the clear read extracted).
    private static func contains(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard needle.count <= haystack.count else { return false }
        return (0...(haystack.count - needle.count)).contains {
            haystack[$0..<($0 + needle.count)].elementsEqual(needle)
        }
    }
}
