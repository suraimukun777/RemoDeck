import Foundation

/// Seconds on a clock that never jumps when the user (or NTP) changes the wall clock, used for
/// every rate limit and timeout. A wall-clock jump backwards would otherwise freeze a window
/// (e.g. `pairing_limited` for an hour). Darwin's CLOCK_MONOTONIC keeps counting while the Mac
/// sleeps, so windows still expire across sleep. Only differences between values are meaningful.
public enum MonotonicClock {
    public static func now() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
    }
}
