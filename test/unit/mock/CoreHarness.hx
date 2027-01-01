package mock;

import live2d.cubism.L2DCore;
import live2d.cubism.core.CubismAPI;

/**
 * Builds an L2DCore on top of the mocks, with the native bridge installed.
 *
 * Tests configure `bridge` / `renderer` first, then call `build()`.
 */
class CoreHarness
{
    public var bridge:MockCubismBridge;
    public var renderer:MockRenderer;

    public function new()
    {
        bridge = new MockCubismBridge();
        bridge.texturePaths = ['textures/00.png'];
        renderer = new MockRenderer();
    }

    public function build():L2DCore
    {
        CubismAPI.setBridge(bridge);
        // The ABI probe result is memoized per process; reset it so each test
        // verifies against its own (possibly deliberately broken) layout.
        @:privateAccess L2DCore.metadataLayoutChecked = false;
        return new L2DCore('models/', 'test.model3.json', renderer);
    }
}
