//
//  PaywallGateViewState.swift
//  Scaffold
//

import Foundation

/// What the paywall gate is currently showing.
///
/// Only `.entitled` renders gated content. `.loading` and `.failed` withhold it, and there
/// is deliberately no case meaning "probably entitled" — the absence of that case is what
/// stops an offline entitlement read from unlocking the product.
///
/// `Equatable` for the same reason as `HomeViewState`: the `@Observable` macro's generated
/// setter only skips redundant invalidations when it can compare the old and new value.
enum PaywallGateViewState: Equatable {
    case loading
    case entitled
    case notEntitled
    case failed(PresentableError)

    /// Whether gated content may be shown. Exists so a caller — or a test — asks the
    /// question in one place instead of re-deriving it from the cases and getting it wrong.
    var isEntitled: Bool {
        self == .entitled
    }
}
