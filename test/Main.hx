package;

import flixel.FlxGame;
import lime.system.System;
import openfl.display.Sprite;
import openfl.events.Event;

class Main extends Sprite
{
    public function new()
    {
        super();

        // Follow the monitor's refresh rate instead of the fixed 60 in Project.xml.
        // Lime treats a window frame rate >= 60 as "vsync driven", so raising the
        // cap is enough - the actual pacing comes from the display.
        var hz = displayRefreshRate();

        // FlxGame args: width, height, state, zoom, updateFramerate, drawFramerate
        addChild(new FlxGame(1280, 720, L2DDemoState, 1, hz, hz));

        // FlxGame sets stage.frameRate in its constructor, but the stage isn't
        // available before this object is added, so apply it once we're on stage.
        addEventListener(Event.ADDED_TO_STAGE, function(_) stage.frameRate = hz);

        trace('[L2DDemo] target frame rate: $hz Hz');
    }

    /**
     * Current display refresh rate in Hz, falling back to 60 when the driver
     * doesn't report one (some report 0).
     */
    static function displayRefreshRate():Int
    {
        var display = System.getDisplay(0);
        if (display != null && display.currentMode != null && display.currentMode.refreshRate > 0)
            return display.currentMode.refreshRate;
        return 60;
    }
}
