import CoreMedia

/// The host clock, which the player and the microphone time stamps both use.
public enum HostClock {
    /// The host time now, in seconds.
    public static func now() -> Double {
        CMClockGetTime(CMClockGetHostTimeClock()).seconds
    }

    /// A host time in seconds as a `CMTime`.
    public static func time(atSeconds seconds: Double) -> CMTime {
        CMTime(seconds: seconds, preferredTimescale: 1_000_000_000)
    }
}
