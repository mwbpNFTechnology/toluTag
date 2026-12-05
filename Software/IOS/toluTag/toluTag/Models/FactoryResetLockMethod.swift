//
//  FactoryResetLockMethod.swift
//  toluTag
//
//  Who can still factory-reset a tag once its factory reset is locked.
//

import Foundation

enum FactoryResetLockMethod: CaseIterable, Identifiable {
    /// A random secret nobody keeps: nobody, ever.
    case random
    /// Whoever knows the PIN, until it's guessed wrong too many times.
    case pin
    /// Only this iPhone, after Face ID.
    case ecKey

    var id: Self { self }

    var title: String {
        switch self {
        case .random: "random"
        case .pin: "pin"
        case .ecKey: "eckey"
        }
    }
}
