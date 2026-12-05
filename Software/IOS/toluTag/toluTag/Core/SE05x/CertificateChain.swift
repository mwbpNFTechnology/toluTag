//
//  CertificateChain.swift
//  toluTag
//
//  Checks a tag's attestation certificate against NXP's roots built into the
//  app (NxpTrustAnchors), and hands back the P-256 key it vouches for.
//  Nothing the tag sends is trusted unless it chains to one of those roots.
//

import CryptoKit
import Foundation
import Security

enum CertificateChain {
    /// Splits a file of back-to-back DER certificates, leaf first. Bytes
    /// after the last whole certificate (padding) are dropped.
    static func split(_ bytes: [UInt8]) -> [[UInt8]] {
        var certificates: [[UInt8]] = []
        var i = 0
        while i < bytes.count, bytes[i] == 0x30, let length = derLength(bytes, at: i + 1) {
            let end = i + 1 + length.header + length.value
            guard end <= bytes.count else { break }
            certificates.append(Array(bytes[i..<end]))
            i = end
        }
        return certificates
    }

    /// The certificate as PEM text, for sharing.
    static func pem(_ der: [UInt8]) -> String {
        let body = Data(der).base64EncodedString(options: [.lineLength64Characters])
        return "-----BEGIN CERTIFICATE-----\n\(body)\n-----END CERTIFICATE-----\n"
    }

    /// The issuer's common name. The issuer comes before the subject in a
    /// certificate, so it's the first CN. For display only.
    static func issuerCommonName(_ der: [UInt8]) -> String? {
        let commonNameOid: [UInt8] = [0x06, 0x03, 0x55, 0x04, 0x03]
        guard let start = (0...max(0, der.count - commonNameOid.count)).first(where: {
            Array(der[$0..<min(der.count, $0 + commonNameOid.count)]) == commonNameOid
        }) else { return nil }
        let stringAt = start + commonNameOid.count
        guard stringAt + 2 <= der.count else { return nil }
        let length = Int(der[stringAt + 1])
        guard length < 0x80, stringAt + 2 + length <= der.count else { return nil }
        return String(bytes: der[(stringAt + 2)..<(stringAt + 2 + length)], encoding: .utf8)
    }

    /// Checks `leaf` against NXP's roots, with `extra` (other certificates the
    /// tag stored) and the built-in intermediates to build the path. Runs off
    /// the main thread. Returns the leaf's key only if the chain holds.
    static func evaluate(leaf: [UInt8], extra: [[UInt8]] = []) async
        -> (key: P256.Signing.PublicKey?, subject: String?, error: String?) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: evaluateNow(leaf: leaf, extra: extra))
            }
        }
    }

    private static func evaluateNow(leaf: [UInt8], extra: [[UInt8]])
        -> (key: P256.Signing.PublicKey?, subject: String?, error: String?) {
        guard let leafCertificate = SecCertificateCreateWithData(nil, Data(leaf) as CFData) else {
            return (nil, nil, "the certificate isn't valid X.509")
        }
        let subject = SecCertificateCopySubjectSummary(leafCertificate) as String?
        let roots = NxpTrustAnchors.roots
        guard roots.count == NxpTrustAnchors.rootDERs.count else {
            return (nil, subject, "NXP's root certificates are missing from the app")
        }
        let others = extra.compactMap { SecCertificateCreateWithData(nil, Data($0) as CFData) }
        let chain = [leafCertificate] + others + NxpTrustAnchors.intermediates

        var trust: SecTrust?
        guard SecTrustCreateWithCertificates(chain as CFArray, SecPolicyCreateBasicX509(), &trust) == errSecSuccess,
              let trust else {
            return (nil, subject, "the certificate check couldn't start")
        }
        SecTrustSetAnchorCertificates(trust, roots as CFArray)
        SecTrustSetAnchorCertificatesOnly(trust, true)
        SecTrustSetNetworkFetchAllowed(trust, false)

        var error: CFError?
        guard SecTrustEvaluateWithError(trust, &error) else {
            let reason = error.map { CFErrorCopyDescription($0) as String } ?? "not trusted"
            return (nil, subject, reason)
        }
        guard let secKey = SecCertificateCopyKey(leafCertificate),
              let x963 = SecKeyCopyExternalRepresentation(secKey, nil) as Data?,
              let key = try? P256.Signing.PublicKey(x963Representation: x963) else {
            return (nil, subject, "the certificate's key isn't a P-256 key")
        }
        return (key, subject, nil)
    }

    /// A DER length field at `index`: how many bytes the field takes, and the
    /// length it encodes.
    private static func derLength(_ bytes: [UInt8], at index: Int) -> (header: Int, value: Int)? {
        guard index < bytes.count else { return nil }
        let first = Int(bytes[index])
        if first < 0x80 { return (1, first) }
        let count = first & 0x7F
        guard (1...3).contains(count), index + count < bytes.count else { return nil }
        let value = bytes[(index + 1)...(index + count)].reduce(0) { ($0 << 8) | Int($1) }
        return (1 + count, value)
    }
}
