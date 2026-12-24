// Copyright 2026 Open Rattle contributors
// SPDX-License-Identifier: Apache-2.0

//! An ordinary Rust program that calls one proved Rattle function.
//!
//! The Rattle side is `../rattle/src/lib.rt`. Its contract is:
//!
//! ```text
//! requires { low ≤ high }
//! ensures  { result ≡ high - low }
//! ```
//!
//! `cargo rattle prove` checks that contract inside Rattle. Nothing checks
//! the Rust side of it: no proof covers this program, and Rattle does not
//! test a `requires` at run time. So this file keeps the one promise the
//! contract needs from its caller, in [`span_length`]: it refuses to call
//! Rattle at all when `low > high`, instead of passing a wrong argument
//! across the border and trusting whatever came back.

extern "C" {
    /// The Rattle function, under the name `#[unsafe(no_mangle)]` exports.
    /// It has a Rust name of its own here, because the safe wrapper below
    /// carries the Rattle function's name.
    ///
    /// # Safety
    ///
    /// The caller must keep the function's `requires`: `low ≤ high`.
    /// Nothing in Rust states that, so callers in this file go through
    /// [`span_length`] below, which checks it first.
    #[link_name = "span_length"]
    fn span_length_ffi(low: u32, high: u32) -> u32;
}

/// Length of the span from `low` to `high`, computed by the proved Rattle
/// function.
///
/// Returns `None` — without calling Rattle — when `low > high`, because
/// that breaks the Rattle function's `requires` and its `ensures` would
/// promise nothing. When it does call, the proof of the Rattle function
/// gives `result == high - low` for the arguments actually passed.
fn span_length(low: u32, high: u32) -> Option<u32> {
    if low > high {
        return None;
    }
    // SAFETY: the check above is exactly the `requires` of `span_length`
    // in Rattle (`low ≤ high`), and both arguments are plain `u32`s, which
    // is all the signature takes.
    Some(unsafe { span_length_ffi(low, high) })
}

fn main() {
    // A call that meets the contract: Rattle returns `high - low`.
    let inside = span_length(3, 10);
    println!("span_length(3, 10) = {inside:?}");
    assert_eq!(inside, Some(7));

    // A call that breaks it: refused at this border. Rattle is not called,
    // so there is no result to trust — only this refusal.
    let outside = span_length(10, 3);
    println!("span_length(10, 3) = {outside:?} (refused: low > high, Rattle not called)");
    assert_eq!(outside, None);
}
