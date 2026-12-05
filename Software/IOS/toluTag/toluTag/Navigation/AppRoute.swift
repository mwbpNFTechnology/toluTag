//
//  AppRoute.swift
//  toluTag
//
//  Every destination reachable through the app's single navigation stack.
//

import Foundation

/// Pre-fills the delete flow from a saved record's "delete" button. Carries the
/// PIN/UserID of a pin-protected key, or the slot of this iPhone's key for an
/// ECKey-bound one, so the session can authorise the delete.
struct DeletePrefill: Hashable {
    let objectID: String
    let pinObjectID: String?
    let pin: String?
    var phoneKeyObjectID: String? = nil
}

enum AppRoute: Hashable {
    // Top-level sections
    case write
    case read
    case keys

    // Write actions
    case createKey
    case writeText
    /// Delete an object. Optionally pre-filled from a saved record's "delete"
    /// button.
    case deleteObject(DeletePrefill?)
    /// Lock a tag's factory reset (DeleteAll): to nobody, a PIN or this iPhone.
    case lockTag
    /// Delete all: factory-reset a tag with its factory-reset credential.
    case factoryReset

    // Read actions
    case scanTag
    case readText
    case signMessage
    case signTypedData
    case collectTags
}
