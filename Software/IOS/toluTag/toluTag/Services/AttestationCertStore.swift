//
//  AttestationCertStore.swift
//  toluTag
//
//  Saved copies of each chip's NXP attestation certificate, keyed by the
//  chip's unique id. A copy is only saved after it passed the full check, and
//  it's checked against NXP's root again every time it's used, so it's as
//  good as the one on the tag, and still there if the tag's copy is erased.
//  Certificates are public, so they live in UserDefaults.
//

import Foundation

enum AttestationCertStore {
    private static let defaultsKey = "toluTag.attestationCertificates"

    static func certificate(forUniqueId uniqueId: String?) -> [UInt8]? {
        guard let uid = CardUid.normalize(uniqueId),
              let data = all()[uid] else { return nil }
        return [UInt8](data)
    }

    static func save(_ certificate: [UInt8], forUniqueId uniqueId: String) {
        guard let uid = CardUid.normalize(uniqueId) else { return }
        var saved = all()
        saved[uid] = Data(certificate)
        UserDefaults.standard.set(saved, forKey: defaultsKey)
    }

    private static func all() -> [String: Data] {
        UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Data] ?? [:]
    }
}
