//
//  Se05xTag+FactoryReset.swift
//  toluTag
//
//  The factory-reset credential (RESERVED_ID_FACTORY_RESET, 0x7FFF0205) and
//  DeleteAll. NXP doesn't provision that credential on an SE051 and anyone
//  may create it, so whoever claims it first decides who can ever wipe the
//  tag. Each lock leaves it under an authentication object's default policy
//  (read only): nobody can delete or replace it, except DeleteAll itself.
//

import Foundation
import Security

extension Se05xTag {
    /// Claims the credential with a random 16-byte UserID that is never kept,
    /// and one allowed attempt, so DeleteAll can never be authorised.
    func lockFactoryResetForever() async throws {
        var secret = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, secret.count, &secret) == errSecSuccess else {
            throw Se05xError.randomUnavailable
        }
        defer { secret.withUnsafeMutableBytes { $0.initializeMemory(as: UInt8.self, repeating: 0) } }
        try await createUserId(objectId: Se05x.reservedFactoryReset, pin: secret,
                               maxAttempts: 1, operation: "lock factory reset")
    }

    /// Claims the credential with a PIN: whoever knows it can factory-reset
    /// the tag, and after `Se05x.pinMaxAttempts` wrong tries nobody can.
    func lockFactoryReset(pin: [UInt8]) async throws {
        try await createUserId(objectId: Se05x.reservedFactoryReset, pin: pin,
                               operation: "lock factory reset")
    }

    /// Claims the credential with this iPhone's public key: only this iPhone,
    /// after Face ID, can factory-reset the tag. Its curve is set up first.
    func lockFactoryReset(phoneKey publicKey: [UInt8]) async throws {
        try await initializeNistP256Curve()
        try await writePhoneKey(Se05x.reservedFactoryReset, publicKey: publicKey)
    }

    /// DeleteAll: erases every object, curve and crypto object NXP didn't
    /// provision, the factory-reset credential included. It must run in a
    /// session opened with that credential, and it ends the session (its
    /// answer isn't wrapped), so later commands go out plain.
    func deleteAll() async throws {
        _ = try await execute(cla: Se05x.cla, ins: Se05x.insMgmt,
                              p1: Se05x.p1Default, p2: Se05x.p2DeleteAll,
                              data: [], operation: "factory reset")
        endSession()
    }
}
