import utest.Runner;
import utest.ui.Report;

/**
 * Headless unit test entry point.
 *
 * Run with:
 *   cd dev/test/unit
 *   haxe unit.hxml
 *
 * These tests never touch the GPU and never load the native library; the
 * native bridge and the renderer are mocked (see mock/). They cover the parts
 * of the library that are pure logic: the batch metadata ABI contract, the WAV
 * decoder used by lip sync, the L2DModelConstants macro output and the log
 * level policy.
 */
class TestMain
{
    static function main()
    {
        var runner = new Runner();
        runner.addCase(new TestL2DLog());
        runner.addCase(new TestMetadataAbi());
        runner.addCase(new TestWavFileAudioSource());
        runner.addCase(new TestModelConstants());
        runner.addCase(new TestCoreBatches());
        Report.create(runner);
        runner.run();
    }
}
