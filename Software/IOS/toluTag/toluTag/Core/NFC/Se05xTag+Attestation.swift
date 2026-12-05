//
//  Se05xTag+Attestation.swift
//  toluTag
//
//  Signed reads: the chip answers with its NXP attestation key, and the
//  certificate for that key. Both run inside whatever session is open.
//

import Foundation
import Security

extension Se05xTag {
    /// Largest certificate slice read at once, so every answer stays under
    /// 256 bytes even when a session wraps it.
    private static let certificateChunk = 192

    /// ReadObject with attestation (INS_READ | INS_ATTEST) under NXP's key
    /// 0xF0000012, ECDSA-SHA256, with a fresh 16-byte random.
    func readWithAttestation(objectId: [UInt8]) async throws -> AttestedRead {
        var freshness = [UInt8](repeating: 0, count: Se05x.attestationFreshnessLength)
        guard SecRandomCopyBytes(kSecRandomDefault, freshness.count, &freshness) == errSecSuccess else {
            throw Se05xError.attestationMalformed
        }
        let ins = Se05x.insRead | Se05x.insAttest
        let payload = Tlv.encode(Se05x.tag1, objectId)
            + Tlv.encode(Se05x.tag5, Se05x.attestationKey)
            + Tlv.encode(Se05x.tag6, [Se05x.sigEcdsaSha256])
            + Tlv.encode(Se05x.tag7, freshness)
        let response = try await execute(cla: Se05x.cla, ins: ins, p1: Se05x.p1Default, p2: Se05x.p2Default,
                                         data: payload, extendedLength: true, operation: "signed read")
        guard let read = AttestedRead(header: [Se05x.cla, ins, Se05x.p1Default, Se05x.p2Default],
                                      payload: payload, requestedObjectId: objectId, response: response) else {
            throw Se05xError.attestationMalformed
        }
        return read
    }

    /// The attestation certificate file (0xF0000013), read in slices.
    func readAttestationCertificate() async throws -> [UInt8] {
        let objectId = Se05x.attestationCertificate
        let size = try await readSize(objectId: objectId)
        var file: [UInt8] = []
        while file.count < size {
            let length = min(Self.certificateChunk, size - file.count)
            let data = Tlv.encode(Se05x.tag1, objectId)
                + Tlv.encode(Se05x.tag2, Self.twoBytes(file.count))
                + Tlv.encode(Se05x.tag3, Self.twoBytes(length))
            let response = try await execute(cla: Se05x.cla, ins: Se05x.insRead,
                                             p1: Se05x.p1Default, p2: Se05x.p2Default,
                                             data: data, extendedLength: true, operation: "read certificate")
            guard let slice = Tlv.findValue(response, tag: Se05x.tag1), !slice.isEmpty else {
                throw Se05xError.attestationMalformed
            }
            file += slice
        }
        return file
    }

    private static func twoBytes(_ value: Int) -> [UInt8] {
        [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)]
    }
}
