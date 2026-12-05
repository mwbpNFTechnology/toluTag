//
//  FactoryResetLockOutcome.swift
//  toluTag
//
//  What locking a tag's factory reset found.
//

import Foundation

enum FactoryResetLockOutcome {
    /// This tap claimed the factory-reset credential with this method.
    case locked(FactoryResetLockMethod)
    /// The credential already holds this iPhone's key: it was locked to this
    /// iPhone before.
    case alreadyThisPhone
    /// The credential already existed, set by someone before (of this type).
    /// Whoever holds it can still wipe the tag; the app can't tell who that is.
    case alreadySet(type: String)
}
