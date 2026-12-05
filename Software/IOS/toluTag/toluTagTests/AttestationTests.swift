//
//  AttestationTests.swift
//  toluTagTests
//
//  The anti-emulation check: signed reads laid out as AN12543 §3.2.7.2 and
//  NXP's se05x_ReadWithAttestation demo sign them, made here with a test key,
//  plus the certificate chain against NXP's roots built into the app.
//

import CryptoKit
import Foundation
import Testing
@testable import toluTag

struct AttestationTests {
    private let objectId: [UInt8] = [0x00, 0x00, 0x00, 0x01]
    private let chipId: [UInt8] = Array(0x01...0x12)
    private let header: [UInt8] = [0x80, 0x22, 0x00, 0x00]
    private let publicKey: [UInt8] = [0x04] + [UInt8](repeating: 0xAB, count: 64)

    /// A self-signed certificate that calls itself "NXP RootCAvExxx" (from
    /// NXP's TLS demo credentials): the kind of lookalike an emulator would use.
    private let lookalikeCertificate = [UInt8](Data(base64Encoded: """
        MIIBszCCAVmgAwIBAgIJAL24Ed8Ph7abMAoGCCqGSM49BAMCMDYxGjAYBgNVBAsMEU5YUCBQbHVnIFRydXN0IENBMRgwFgYDVQQDDA9OWFAgUm9vdENBdkV4eHgwHhcNMTkwMjEzMTUxOTM1WhcNMzEwMjEwMTUxOTM1WjA2MRowGAYDVQQLDBFOWFAgUGx1ZyBUcnVzdCBDQTEYMBYGA1UEAwwPTlhQIFJvb3RDQXZFeHh4MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAELUFa5efXelN8eL746pi0S3BiWuBfsxFJlsgOSCQ1T7D7Y8yLllEKShKrLbCSwCVwzXh4r6gyIIKSKI347T0aQqNQME4wHQYDVR0OBBYEFGXJl+PRWPn4RZn0CimIZ+PVGomFMB8GA1UdIwQYMBaAFGXJl+PRWPn4RZn0CimIZ+PVGomFMAwGA1UdEwQFMAMBAf8wCgYIKoZIzj0EAwIDSAAwRQIgBSMlLwokvBFB5qYW467GX0FclavV8u0FaDcWK+ysvuECIQDnRKySKLaTVZbM26kAKbrLqxjdCQ4I762K1jcrwWFKAg==
        """.filter { !$0.isWhitespace })!)

    /// The attestation certificate read from a real SE051C (applet 7.2.0).
    private let se051cCertificate = [UInt8](Data(base64Encoded: """
        MIIBzzCCAXagAwIBAgIUBABQAbi/8DZQvfMEVjPqyCGQAAIwCgYIKoZIzj0EAwIwVTEXMBUGA1UECwwOUGx1ZyBhbmQgVHJ1c3QxDDAKBgNVBAoMA05YUDEsMCoGA1UEAwwjTlhQIEludGVybWVkaWF0ZS1BdHRlc3RhdGlvbkNBdkUyMDYwIBcNMjUwNjEyMDAwMDAwWhgPMjA1MDA2MDYwMDAwMDBaMF0xFzAVBgNVBAsMDlBsdWcgYW5kIFRydXN0MQwwCgYDVQQKDANOWFAxNDAyBgNVBAMMK0F0dGVzdC0wNDAwNTAwMUI4QkZGMDM2NTBCREYzMDQ1NjMzRUFDODIxOTAwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAR4pdfzOgmXQo3ii5oOD70xyFxMMyTTt11CpEMxlZvB9U0S5UydEv/fR/BGWyIyVFXuJ4VhQlnrbP7tZ0NMdzs5oxowGDAJBgNVHRMEAjAAMAsGA1UdDwQEAwIHgDAKBggqhkjOPQQDAgNHADBEAiAuLrHlTlghwAxro3294WMyCQK/nVAq3v4Sv2185XcYaQIgROXuAlK57AQxfpYGqE6CY5aASzgGGW2ZzV4PxUbaUSU=
        """.filter { !$0.isWhitespace })!)

    // MARK: - Building a chip's answer

    private func freshness(_ byte: UInt8) -> [UInt8] {
        [UInt8](repeating: byte, count: Se05x.attestationFreshnessLength)
    }

    private func payload(_ freshness: [UInt8]) -> [UInt8] {
        Tlv.encode(Se05x.tag1, objectId) + Tlv.encode(Se05x.tag5, Se05x.attestationKey)
            + Tlv.encode(Se05x.tag6, [Se05x.sigEcdsaSha256]) + Tlv.encode(Se05x.tag7, freshness)
    }

    /// Object id, type, auth indicator, the fixed header, one policy rule,
    /// then origin and version: the layout ObjectAttributes reads.
    private func attributes(origin: UInt8) -> [UInt8] {
        objectId + [0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
            + [0x08, 0x00, 0x00, 0x00, 0x02, 0x00, 0x0C, 0x20, 0x00]
            + [origin, 0x00, 0x00, 0x00, 0x01]
    }

    private func tlvs(origin: UInt8, longForm: Bool = false) -> [UInt8] {
        let parts: [(UInt8, [UInt8])] = [
            (Se05x.tag1, publicKey), (Se05x.tag2, chipId), (Se05x.tag3, attributes(origin: origin)),
            (Se05x.tag4, [0x00, 0x41]), (Se05x.tagTimestamp, [UInt8](repeating: 0x07, count: 12))
        ]
        return parts.flatMap { tag, value in
            longForm ? [tag, 0x82, 0x00, UInt8(value.count)] + value : Tlv.encode(tag, value)
        }
    }

    /// The chip's answer: `returned` TLVs and a signature over SHA-256 of
    /// `command`, then `signedTlvs`.
    private func answer(signer: P256.Signing.PrivateKey, command: [UInt8],
                        signedTlvs: [UInt8], returned: [UInt8]) throws -> [UInt8] {
        let signature = try signer.signature(for: Array(SHA256.hash(data: command)) + signedTlvs)
        return returned + Tlv.encode(Se05x.tagSignature, [UInt8](signature.derRepresentation))
    }

    private func extendedCommand(_ payload: [UInt8]) -> [UInt8] {
        header + [0x00, 0x00, UInt8(payload.count)] + payload
    }

    private func read(signer: P256.Signing.PrivateKey, origin: UInt8 = 0x02) throws -> AttestedRead {
        let payload = payload(freshness(0x11))
        let response = try answer(signer: signer, command: extendedCommand(payload),
                                  signedTlvs: tlvs(origin: origin), returned: tlvs(origin: origin))
        return try #require(AttestedRead(header: header, payload: payload, requestedObjectId: objectId, response: response))
    }

    // MARK: - The chip's signature

    @Test func acceptsTheChipsSignature() throws {
        let chip = P256.Signing.PrivateKey()
        let read = try read(signer: chip)
        #expect(read.isSigned(by: chip.publicKey))
        #expect(read.value == publicKey)
        #expect(read.chipId == chipId)
        #expect(read.attestedObjectId == objectId)
        #expect(ObjectAttributes.parse(read.attributes)?.origin == .onChip)
    }

    @Test func acceptsAShortLcAndLongFormLengths() throws {
        let chip = P256.Signing.PrivateKey()
        let payload = payload(freshness(0x22))
        let response = try answer(signer: chip, command: header + [UInt8(payload.count)] + payload,
                                  signedTlvs: tlvs(origin: 0x02, longForm: true), returned: tlvs(origin: 0x02))
        let read = try #require(AttestedRead(header: header, payload: payload, requestedObjectId: objectId, response: response))
        #expect(read.isSigned(by: chip.publicKey))
    }

    /// A PIN session wraps the command with an Le, and the chip hashes the
    /// command as it got it.
    @Test func acceptsACommandHashedWithItsLe() throws {
        let chip = P256.Signing.PrivateKey()
        let payload = payload(freshness(0x66))
        for command in [header + [UInt8(payload.count)] + payload + [0x00],
                        extendedCommand(payload) + [0x00, 0x00]] {
            let response = try answer(signer: chip, command: command,
                                      signedTlvs: tlvs(origin: 0x02), returned: tlvs(origin: 0x02))
            let read = try #require(AttestedRead(header: header, payload: payload, requestedObjectId: objectId, response: response))
            #expect(read.isSigned(by: chip.publicKey))
        }
    }

    @Test func rejectsAnImportedKeyRelabelledAsOnChip() throws {
        let chip = P256.Signing.PrivateKey()
        let payload = payload(freshness(0x33))
        // Signed as EXTERNAL (imported), returned claiming INTERNAL.
        let response = try answer(signer: chip, command: extendedCommand(payload),
                                  signedTlvs: tlvs(origin: 0x01), returned: tlvs(origin: 0x02))
        let read = try #require(AttestedRead(header: header, payload: payload, requestedObjectId: objectId, response: response))
        #expect(!read.isSigned(by: chip.publicKey))
    }

    @Test func rejectsAReplayedAnswer() throws {
        let chip = P256.Signing.PrivateKey()
        // The chip answered an older command carrying another random.
        let response = try answer(signer: chip, command: extendedCommand(payload(freshness(0x44))),
                                  signedTlvs: tlvs(origin: 0x02), returned: tlvs(origin: 0x02))
        let read = try #require(AttestedRead(header: header, payload: payload(freshness(0x55)),
                                             requestedObjectId: objectId, response: response))
        #expect(!read.isSigned(by: chip.publicKey))
    }

    @Test func rejectsAnotherKeysSignature() throws {
        let read = try read(signer: P256.Signing.PrivateKey())
        #expect(!read.isSigned(by: P256.Signing.PrivateKey().publicKey))
    }

    // MARK: - NXP's certificate chain

    @Test func pinsNxpsRoots() throws {
        let fingerprints = NxpTrustAnchors.rootDERs.map { Hex.string(Array(SHA256.hash(data: $0))) }
        #expect(fingerprints == [
            "c2cd66dee26e4e28d3461c4bb79a75aea24cce7dd9d0b99f4a103b54e2a6d9b6",   // RootCAvE305
            "0f353c72ce51d0851f39c3bab7867834e625e9241a226dfd5a11b51e7211f49d"    // RootCAvE506
        ])
        #expect(NxpTrustAnchors.roots.count == NxpTrustAnchors.rootDERs.count)
        #expect(NxpTrustAnchors.intermediates.count == NxpTrustAnchors.intermediateDERs.count)
    }

    /// A real SE051C's attestation certificate (0xF0000013), issued by
    /// Intermediate-AttestationCAvE206 under RootCAvE506.
    @Test func acceptsARealSe051cCertificate() async throws {
        let leaf = try #require(CertificateChain.split(se051cCertificate).first)
        let chain = await CertificateChain.evaluate(leaf: leaf)
        #expect(chain.error == nil)
        #expect(chain.key != nil)
        #expect(chain.subject == "Attest-04005001B8BFF03650BDF3045633EAC82190")
        #expect(CertificateChain.issuerCommonName(leaf) == "NXP Intermediate-AttestationCAvE206")
    }

    @Test func splitsBackToBackCertificates() {
        let leaf = NxpTrustAnchors.intermediateDERs[1]
        let parts = CertificateChain.split(leaf + NxpTrustAnchors.intermediateDERs[0] + [0x00, 0x00, 0xFF])
        #expect(parts == [leaf, NxpTrustAnchors.intermediateDERs[0]])
    }

    @Test func acceptsACertificateNxpIssued() async throws {
        let leaf = NxpTrustAnchors.intermediateDERs[1]   // CloudConn A201, issued via 4LayerCAvE205
        let chain = await CertificateChain.evaluate(leaf: leaf)
        #expect(chain.error == nil)
        #expect(chain.key != nil)
        #expect(CertificateChain.issuerCommonName(leaf) == "NXP Intermediate-4LayerCAvE205")
    }

    @Test func rejectsALookalikeCertificate() async {
        let chain = await CertificateChain.evaluate(leaf: lookalikeCertificate)
        #expect(chain.key == nil)
        #expect(chain.error != nil)
    }

    // MARK: - The whole check fails closed

    @Test func emulatorWithACopiedNxpCertificateIsNotVerified() async throws {
        // A genuine NXP certificate, but the answer is signed by the
        // emulator's own key: it doesn't have the chip's.
        var evidence = AttestationEvidence()
        evidence.read = try read(signer: P256.Signing.PrivateKey())
        evidence.certificate = NxpTrustAnchors.intermediateDERs[1]
        let result = await AttestationVerifier.verify(evidence, requestedObjectId: "00000001",
                                                      plainPublicKey: "0x" + Hex.string(publicKey))
        #expect(!result.isVerified)
        #expect(result.uniqueId == nil)
        #expect(result.origin == nil)
    }

    @Test func emulatorWithItsOwnCertificateIsNotVerified() async throws {
        var evidence = AttestationEvidence()
        evidence.read = try read(signer: P256.Signing.PrivateKey())
        evidence.certificate = lookalikeCertificate
        let result = await AttestationVerifier.verify(evidence, requestedObjectId: "00000001", plainPublicKey: nil)
        #expect(!result.isVerified)
        #expect(result.uniqueId == nil)
        #expect(result.origin == nil)
    }

    @Test func missingCertificateIsNotVerified() async throws {
        var evidence = AttestationEvidence()
        evidence.read = try read(signer: P256.Signing.PrivateKey())
        let result = await AttestationVerifier.verify(evidence, requestedObjectId: "00000001", plainPublicKey: nil)
        #expect(!result.isVerified)
        #expect(result.uniqueId == nil)
    }

    @Test func noSignedReadIsNotVerified() async {
        var evidence = AttestationEvidence()
        evidence.certificate = NxpTrustAnchors.intermediateDERs[1]
        evidence.readError = "signed read failed (SW=6985)"
        let result = await AttestationVerifier.verify(evidence, requestedObjectId: nil, plainPublicKey: nil)
        #expect(!result.isVerified)
        #expect(result.failureReason?.contains("6985") == true)
    }

    @Test func aFreshResultCountsAsNotVerified() {
        #expect(!TagAuthenticity().isVerified)
    }
}
