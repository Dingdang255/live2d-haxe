import utest.Assert;
import mock.CoreHarness;
import mock.MockDrawable;

/**
 * Batch construction inside L2DCore, driven by a mocked native bridge so it runs
 * headlessly. These assertions pin the batch key semantics documented in
 * .docs/BACKEND_GUIDE.md: (texture, blendMode, maskGroup, mulColor, scrColor, opacity).
 */
class TestCoreBatches extends utest.Test
{
    var h:CoreHarness;

    function setup()
        h = new CoreHarness();

    function testIdenticalDrawablesMergeIntoOneBatch()
    {
        h.bridge.addDrawable();
        h.bridge.addDrawable();
        h.bridge.addDrawable();

        var core = h.build();
        core.render();

        Assert.equals(1, core.batchCount);
        Assert.equals(1, h.renderer.texturedDrawCalls, 'One draw call per batch');
        Assert.equals(9, h.renderer.drawVertexCounts[0], '3 drawables x 3 vertices');
    }

    function testBlendModeChangeSplitsBatches()
    {
        h.bridge.addDrawable(new MockDrawable(0));
        var middle = new MockDrawable(1);
        middle.blendMode = 1;
        h.bridge.addDrawable(middle);
        h.bridge.addDrawable(new MockDrawable(2));

        var core = h.build();
        core.render();

        Assert.equals(3, core.batchCount);
        Assert.equals(3, h.renderer.texturedDrawCalls);
    }

    function testInvisibleDrawablesAreDropped()
    {
        h.bridge.addDrawable(new MockDrawable(0));
        var hidden = new MockDrawable(1);
        hidden.visible = false;
        h.bridge.addDrawable(hidden);
        h.bridge.addDrawable(new MockDrawable(2));

        var core = h.build();
        core.render();

        Assert.equals(1, core.batchCount);
        Assert.equals(6, h.renderer.drawVertexCounts[0], 'Only the two visible drawables');
    }

    function testNearZeroOpacityDrawablesAreDropped()
    {
        h.bridge.addDrawable(new MockDrawable(0));
        var faded = new MockDrawable(1);
        faded.opacity = 0.001;
        h.bridge.addDrawable(faded);

        var core = h.build();
        core.render();

        Assert.equals(1, core.batchCount);
        Assert.equals(3, h.renderer.drawVertexCounts[0]);
    }

    function testMultiplyColorSplitsBatchesOnShaderPath()
    {
        h.bridge.addDrawable(new MockDrawable(0));
        var tinted = new MockDrawable(1);
        tinted.mulColor = [0.5, 0.5, 0.5];
        h.bridge.addDrawable(tinted);

        var core = h.build();
        core.render();

        Assert.equals(2, core.batchCount, 'Different multiply color breaks the batch key');
    }

    function testPartiallyTransparentDrawableSplitsBatchOnShaderPath()
    {
        h.bridge.addDrawable(new MockDrawable(0));
        var half = new MockDrawable(1);
        half.opacity = 0.5;
        h.bridge.addDrawable(half);

        var core = h.build();
        core.render();

        Assert.equals(2, core.batchCount);
    }

    function testMaskGroupsSplitBatches()
    {
        // Drawable 0 is masked by drawable 2, so it lands in mask group 0 while
        // drawables 1 and 2 stay in the unmasked group.
        var masked = new MockDrawable(0);
        masked.masks = [2];
        h.bridge.addDrawable(masked);
        h.bridge.addDrawable(new MockDrawable(1));
        h.bridge.addDrawable(new MockDrawable(2));

        var core = h.build();
        core.render();

        Assert.equals(2, core.batchCount);
    }

    function testNonShaderPathOnlyBatchesDefaultStyle()
    {
        h.renderer.shaderMaskSupported = false;
        h.bridge.addDrawable(new MockDrawable(0));
        h.bridge.addDrawable(new MockDrawable(1));

        var core = h.build();
        core.render();

        Assert.equals(1, core.batchCount);
        Assert.equals(1, h.renderer.texturedDrawCalls, 'Fallback path draws batches directly');

        h.renderer.resetRecords();
        var tinted = new MockDrawable(2);
        tinted.mulColor = [0.5, 0.5, 0.5];
        h.bridge.addDrawable(tinted);

        var core2 = h.build();
        core2.render();

        Assert.equals(2, core2.batchCount, 'Non-default color cannot batch without a shader');
        Assert.equals(2, h.renderer.texturedDrawCalls,
            'Fallback path: one batch draw + one individual draw');
    }
}
