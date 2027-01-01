import utest.Assert;
import live2d.cubism.L2DLog;

/**
 * Log level policy: a message is emitted when its level is greater than or
 * equal to the configured level.
 */
class TestL2DLog extends utest.Test
{
    var savedLevel:L2DLogLevel;

    function setup()
        savedLevel = L2DLog.level;

    function teardown()
        L2DLog.level = savedLevel;

    function testLevelOrdering()
    {
        // Documented ordering: Debug < Info < Warn < Error < None.
        Assert.equals(3, (L2DLogLevel.Error : Int));
        Assert.isTrue((L2DLogLevel.None : Int) > (L2DLogLevel.Error : Int));
        Assert.isTrue((L2DLogLevel.Error : Int) > (L2DLogLevel.Warn : Int));
        Assert.isTrue((L2DLogLevel.Warn : Int) > (L2DLogLevel.Info : Int));
        Assert.isTrue((L2DLogLevel.Info : Int) > (L2DLogLevel.Debug : Int));
    }

    function testInfoLevelPrintsInfoAndAbove()
    {
        L2DLog.level = L2DLogLevel.Info;

        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Debug), 'Debug is below Info');
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Info), 'Info prints at its own level');
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Warn));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Error));
    }

    function testWarnLevelPrintsWarnAndAbove()
    {
        L2DLog.level = L2DLogLevel.Warn;

        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Debug));
        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Info));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Warn));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Error));
    }

    function testErrorLevelPrintsOnlyErrors()
    {
        L2DLog.level = L2DLogLevel.Error;

        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Info));
        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Warn));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Error));
    }

    function testDebugLevelPrintsEverything()
    {
        L2DLog.level = L2DLogLevel.Debug;

        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Debug));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Info));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Warn));
        Assert.isTrue(L2DLog.enabled(L2DLogLevel.Error));
    }

    function testNoneIsSilent()
    {
        L2DLog.level = L2DLogLevel.None;

        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Debug));
        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Info));
        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Warn));
        Assert.isFalse(L2DLog.enabled(L2DLogLevel.Error));
    }
}
