//
//  ReviewRequest.swift
//  Scaffold
//

import StoreKit
import SwiftUI

extension View {
    /// Asks StoreKit for a rating when `isEligible` turns true, sets it back to false, then
    /// calls `onRequested`.
    ///
    /// ```swift
    /// .requestReview(when: $viewModel.isReviewDue) { viewModel.reviewRequested() }
    /// ```
    ///
    /// The view model decides when (`ReviewPrompter` holds the budget); this only performs
    /// it. Record the ask in `onRequested` whether or not a prompt appeared: StoreKit shows
    /// at most three a year, may show none, and never says which. Set the binding from a
    /// value moment, never from a button tap — the call may present nothing, and a button
    /// that sometimes does nothing reads as broken. Prompts always appear in development
    /// builds and never in TestFlight.
    func requestReview(when isEligible: Binding<Bool>, onRequested: @escaping () -> Void) -> some View {
        modifier(ReviewRequest(isEligible: isEligible, onRequested: onRequested))
    }
}

private struct ReviewRequest: ViewModifier {
    @Environment(\.requestReview) private var requestReview

    @Binding var isEligible: Bool
    let onRequested: () -> Void

    func body(content: Content) -> some View {
        // `initial` so a binding that is already true when the view appears still asks.
        content.onChange(of: isEligible, initial: true) { _, eligible in
            guard eligible else { return }
            // Reset first, so a second change while StoreKit is deciding cannot ask twice.
            isEligible = false
            requestReview()
            onRequested()
        }
    }
}
