//
//  FactoryResetOutcome.swift
//  toluTag
//
//  What a factory reset (DeleteAll) did.
//

import Foundation

enum FactoryResetOutcome {
    /// Every key and file was erased. Says whether NXP's certificate was
    /// written back, and whether the factory reset was locked again.
    case reset(certificateRestored: Bool, lockedAgain: Bool)
    /// The tag has no factory-reset credential, so nobody can reset it yet.
    case noCredential
}
