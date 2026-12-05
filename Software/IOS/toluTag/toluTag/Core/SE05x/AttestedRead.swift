//
//  AttestedRead.swift
//  toluTag
//
//  One ReadObject answered with attestation (AN12543 §3.2.7.2, Table 128):
//  the object's value, the chip's unique id, the object's attributes (origin
//  included), its size and a timestamp, all signed by the chip's NXP
//  attestation key 0xF0000012.
//
//  What the chip signs: SHA-256 of the command, then TLVs 41, 42, 43, 44 and
//  4F exactly as it returned them. Our 16-byte random is in that command, so
//  an old answer can't be replayed. NXP's middleware hashes the header, a
//  three-byte Lc and the payload. Inside a PIN session the chip hashes the
//  command as it got it, so an Le sent with it counts too. The spec doesn't
//  pin these down, or which length form the TLVs use, so each form is tried.
//  Every form still carries our random and object id, so none of them is any
//  easier to forge.
//

import CryptoKit
import Foundation

struct AttestedRead {
    /// The command as sent, without Lc or Le: CLA INS P1 P2.
    let header: [UInt8]
    /// The command payload: object id, attestation key, algorithm, our random.
    let payload: [UInt8]
    /// The object id this read asked for.
    let requestedObjectId: [UInt8]

    /// TLV 41: the object's value (a key pair's public key). Absent when the
    /// object can't be read in this session.
    let value: [UInt8]?
    /// TLV 42: the chip's 18-byte unique id.
    let chipId: [UInt8]
    /// TLV 43: the object's attributes, origin included.
    let attributes: [UInt8]
    /// TLV 52: the DER-encoded ECDSA signature.
    let signature: [UInt8]
    /// TLVs 41…4F exactly as the chip returned them.
    private let signedElements: [(tag: UInt8, value: [UInt8], raw: [UInt8])]

    init?(header: [UInt8], payload: [UInt8], requestedObjectId: [UInt8], response: [UInt8]) {
        guard header.count == 4, let elements = Tlv.elements(response),
              let signatureIndex = elements.firstIndex(where: { $0.tag == Se05x.tagSignature }) else {
            return nil
        }
        let signed = Array(elements[..<signatureIndex])
        func value(_ tag: UInt8) -> [UInt8]? { signed.first { $0.tag == tag }?.value }

        guard let chipId = value(Se05x.tag2), chipId.count == Se05x.uniqueIdLength,
              let attributes = value(Se05x.tag3), attributes.count >= 4 else {
            return nil
        }
        self.header = header
        self.payload = payload
        self.requestedObjectId = requestedObjectId
        self.value = value(Se05x.tag1)
        self.chipId = chipId
        self.attributes = attributes
        self.signature = elements[signatureIndex].value
        self.signedElements = signed
    }

    /// The object id inside the signed attributes.
    var attestedObjectId: [UInt8] { Array(attributes.prefix(4)) }

    /// True when `key` signed this answer to our command.
    func isSigned(by key: P256.Signing.PublicKey) -> Bool {
        guard let ecdsa = try? P256.Signing.ECDSASignature(derRepresentation: signature) else { return false }
        return signatureInputs.contains { key.isValidSignature(ecdsa, for: $0) }
    }

    /// Every byte string the chip may have signed for this answer.
    var signatureInputs: [[UInt8]] {
        let asReturned: [UInt8] = signedElements.flatMap(\.raw)
        let longForm: [UInt8] = signedElements.flatMap { element -> [UInt8] in
            [element.tag, 0x82] + Self.twoBytes(element.value.count) + element.value
        }
        let tlvForms = Self.unique([asReturned, longForm])
        return commandForms.flatMap { command in
            let digest = Array(SHA256.hash(data: command))
            return tlvForms.map { digest + $0 }
        }
    }

    /// The plain command as the chip may have hashed it: CLA as sent or with
    /// the secure-messaging bit; an Lc that is extended (how NXP's middleware
    /// sends ReadObject), short or left out; and with or without an Le.
    private var commandForms: [[UInt8]] {
        var lcForms: [[UInt8]] = [[0x00] + Self.twoBytes(payload.count), []]
        if payload.count <= 0xFF { lcForms.insert([UInt8(payload.count)], at: 1) }
        let tail = Array(header.dropFirst())
        let forms = [header[0], header[0] | 0x04].flatMap { cla in
            lcForms.flatMap { lc -> [[UInt8]] in
                let command = [cla] + tail + lc + payload
                let le: [UInt8] = lc.count == 3 ? [0x00, 0x00] : [0x00]
                return [command, command + le]
            }
        }
        return Self.unique(forms)
    }

    private static func twoBytes(_ count: Int) -> [UInt8] {
        [UInt8(truncatingIfNeeded: count >> 8), UInt8(truncatingIfNeeded: count)]
    }

    private static func unique(_ items: [[UInt8]]) -> [[UInt8]] {
        var seen = Set<[UInt8]>()
        return items.filter { seen.insert($0).inserted }
    }
}
