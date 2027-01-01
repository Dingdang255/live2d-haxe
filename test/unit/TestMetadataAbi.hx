import utest.Assert;
import mock.CoreHarness;

/**
 * The batch metadata record layout is written twice: once as L2DBatchMeta in
 * dev/native/live2d/live2d_capi.cpp and once as the META_OFF_* constants in
 * L2DCore. These tests cover the self-check that keeps the two copies honest.
 */
class TestMetadataAbi extends utest.Test
{
    function testMatchingLayoutLoadsModel()
    {
        var h = new CoreHarness();
        h.bridge.addDrawable();
        var core = h.build();

        Assert.notNull(core);
        Assert.equals(0, core.batchCount, 'No render yet, so no batches');
    }

    function testDriftedLayoutThrows()
    {
        var h = new CoreHarness();
        h.bridge.addDrawable();
        // Simulate inserting a field before mulR on the native side: every
        // later offset shifts by 4 while the Haxe constants stay unchanged.
        h.bridge.layoutOverride = [1, 48,
                                   0, 4, 8, 12, 16, 24, 28, 32, 36, 40, 44, 48,
                                   12];

        Assert.raises(function() { h.build(); }, String);
    }

    function testMissingProbeDoesNotThrow()
    {
        var h = new CoreHarness();
        h.bridge.addDrawable();
        // Older native build without l2d_get_batch_metadata_layout.
        h.bridge.layoutOverride = [];

        var core = h.build();
        Assert.notNull(core, 'An unavailable probe must not break model loading');
    }

    function testStrideMismatchThrows()
    {
        var h = new CoreHarness();
        h.bridge.addDrawable();
        h.bridge.layoutOverride = [1, 52,
                                   0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44,
                                   12];

        Assert.raises(function() { h.build(); }, String);
    }
}
