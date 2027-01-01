package live2d.cubism;

/**
 * Severity levels, ordered from least to most severe.
 *
 * Ordering matters: a message is emitted when its own level is greater than or
 * equal to the configured {@link L2DLog.level}.
 */
enum abstract L2DLogLevel(Int) from Int to Int
{
    /** Per-frame / per-drawable diagnostics. */
    var Debug = 0;
    /** Model load progress, resolved paths, backend selection. */
    var Info = 1;
    /** Recoverable problems: missing texture, mask pool overflow, ABI probe absent. */
    var Warn = 2;
    /** Hard failures: unreadable model, incompatible moc3, ABI mismatch. */
    var Error = 3;
    /** Silence everything. */
    var None = 4;
}

/**
 * Library-wide logging switch.
 *
 * `trace()` maps to console.log on JS and stdout on HL, so a library that calls
 * it unconditionally floods the host application on every model load. All
 * library output goes through this class instead.
 *
 * `level` is the minimum severity that gets printed:
 *
 * | `L2DLog.level` | Printed                        |
 * |----------------|--------------------------------|
 * | `Debug`        | Debug, Info, Warn, Error       |
 * | `Info`         | Info, Warn, Error              |
 * | `Warn`         | Warn, Error                    |
 * | `Error`        | Error                          |
 * | `None`         | nothing                        |
 *
 * The default (`Error`) keeps model-load chatter quiet while still surfacing
 * real failures.
 *
 * ```haxe
 * L2DLog.level = L2DLogLevel.Info; // verbose: model load progress
 * L2DLog.level = L2DLogLevel.None; // total silence
 * ```
 *
 * Hot paths (per-frame, per-drawable) should guard the call site so the string
 * interpolation is skipped entirely when the level is off:
 *
 * ```haxe
 * if (L2DLog.enabled(L2DLogLevel.Warn)) L2DLog.warn('null texture: $texIdx');
 * ```
 */
class L2DLog
{
    /** Messages below this level are dropped. */
    public static var level:L2DLogLevel = L2DLogLevel.Error;

    /** Whether a message at `msgLevel` would be emitted right now. */
    public static inline function enabled(msgLevel:L2DLogLevel):Bool
        return (msgLevel : Int) >= (level : Int);

    public static function debug(msg:String):Void
    {
        if (enabled(L2DLogLevel.Debug)) output(msg);
    }

    public static function info(msg:String):Void
    {
        if (enabled(L2DLogLevel.Info)) output(msg);
    }

    public static function warn(msg:String):Void
    {
        if (enabled(L2DLogLevel.Warn)) output(msg);
    }

    public static function error(msg:String):Void
    {
        if (enabled(L2DLogLevel.Error)) output(msg);
    }

    // Messages already carry their own [L2D ...] tag, so no extra prefix is
    // added here; the level only decides whether the line is emitted.
    static function output(msg:String):Void
        trace(msg);
}
