import Foundation

/// Converts a raw scroll delta from the wire into a safe ``Int32`` wheel unit.
/// Returns ``nil`` for any non-finite input (NaN, ±infinity), preventing the two
/// trap paths that exist in a naïve ``Int32(Float)`` cast:
///   1. ``Float(Int32.max)`` rounds up to 2 147 483 648.0 — one above the representable
///      maximum — so clamping to that value and casting still traps.
///   2. ``Int32(Float.nan)`` and ``Int32(Float.infinity)`` are undefined behaviour.
///
/// The negated delta is clamped to ±1 000 000 pixels, a physically unreachable scroll
/// magnitude that keeps the result well inside ``Int32`` range while preserving the
/// sign convention (positive `dy` → scroll up) expected by ``CGEvent``.
public enum ScrollDeltaClamp {
    private static let limit: Float = 1_000_000

    /// - Parameter dy: Raw vertical delta received from the network, in pixels.
    /// - Returns: Negated, clamped scroll delta ready for ``CGEvent`` wheel1, or ``nil``
    ///   if `dy` is not finite.
    public static func clamp(_ dy: Float) -> Int32? {
        guard dy.isFinite else { return nil }
        return Int32(max(-limit, min(limit, -dy)))
    }
}
