import utest.Assert;
import haxe.io.Bytes;
import live2d.cubism.ext.L2DWavFileAudioSource;

/**
 * Pure-Haxe WAV decoding + RMS sliding window used by lip sync.
 * Builds WAV files in memory, so no asset files are needed.
 */
class TestWavFileAudioSource extends utest.Test
{
    // ===== Parsing =====

    function testMonoDurationAndTime()
    {
        var wav = L2DWavFileAudioSource.fromBytes(buildWav([0, 10000, -10000, 0], 1, 1000));

        Assert.floatEquals(0.004, wav.duration, 0.0001);
        Assert.floatEquals(0.0, wav.currentTime, 0.0001);
        Assert.isFalse(wav.finished);
    }

    function testStereoDurationAccountsForChannels()
    {
        var samples = [0, 0, 1000, 1000, -1000, -1000, 0, 0];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 2, 1000));

        Assert.floatEquals(0.004, wav.duration, 0.0001);
    }

    function testUnknownChunkIsSkipped()
    {
        var wav = L2DWavFileAudioSource.fromBytes(buildWav([0, 100, 200, 300], 1, 1000, 4));

        Assert.floatEquals(0.004, wav.duration, 0.0001);
    }

    function testExtraFmtBytesAreSkipped()
    {
        var wav = L2DWavFileAudioSource.fromBytes(buildWav([0, 100, 200, 300], 1, 1000, 0, 2));

        Assert.floatEquals(0.004, wav.duration, 0.0001);
    }

    function testNonRiffThrows()
    {
        var bytes = Bytes.alloc(16);
        writeTag(bytes, 0, 'NOPE');

        Assert.raises(function() {
            L2DWavFileAudioSource.fromBytes(bytes);
        }, String);
    }

    // ===== RMS =====

    function testRmsOfSilenceIsZero()
    {
        var zeros = [for (i in 0...100) 0];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(zeros, 1, 1000));

        Assert.floatEquals(0.0, wav.getAmplitude(), 0.0001);
    }

    function testRmsScalesIntoUnitRange()
    {
        // 3276 / 32768 ≈ 0.1 RMS, scaled by 3 => ≈ 0.3
        var samples = [for (i in 0...100) 3276];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));

        Assert.floatEquals(0.3, wav.getAmplitude(), 0.01);
    }

    function testRmsIsClampedToOne()
    {
        var samples = [for (i in 0...100) 32767];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));

        Assert.floatEquals(1.0, wav.getAmplitude(), 0.0001);
    }

    function testWindowSizeLimitsSamplesUsed()
    {
        // First half loud, second half silent, 4-sample window.
        var samples = [for (i in 0...4) 32767];
        for (i in 0...4) samples.push(0);
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));
        wav.setWindowSize(4);

        wav.update(0.004);
        Assert.floatEquals(0.004, wav.currentTime, 0.0001);
        Assert.floatEquals(0.0, wav.getAmplitude(), 0.0001, 'Window sits in the silent half');
    }

    // ===== Position tracking =====

    function testSelfAdvanceWrapsWhenLooping()
    {
        var samples = [for (i in 0...1000) 0];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));
        wav.looping = true;

        wav.update(0.5);
        Assert.floatEquals(0.5, wav.currentTime, 0.001);

        wav.update(0.7);
        Assert.floatEquals(0.2, wav.currentTime, 0.001);
    }

    function testSelfAdvanceClampsWhenNotLooping()
    {
        var samples = [for (i in 0...1000) 0];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));
        wav.looping = false;

        wav.update(2.0);

        Assert.isTrue(wav.finished);
        Assert.floatEquals(0.999, wav.currentTime, 0.001);
    }

    function testPositionProviderOverridesSelfAdvance()
    {
        var samples = [for (i in 0...1000) 0];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));
        wav.positionProvider = function() return 0.25;

        wav.update(0.016);

        Assert.floatEquals(0.25, wav.currentTime, 0.001);
    }

    function testRewindResetsPosition()
    {
        var samples = [for (i in 0...1000) 0];
        var wav = L2DWavFileAudioSource.fromBytes(buildWav(samples, 1, 1000));

        wav.update(0.5);
        wav.rewind();

        Assert.floatEquals(0.0, wav.currentTime, 0.0001);
    }

    function testEmptySourceIsInert()
    {
        var wav = new L2DWavFileAudioSource();

        Assert.floatEquals(0.0, wav.getAmplitude(), 0.0001);
        Assert.floatEquals(0.0, wav.duration, 0.0001);
        Assert.isFalse(wav.finished);
        wav.update(0.016);
        Assert.floatEquals(0.0, wav.currentTime, 0.0001);
    }

    // ===== Helpers =====

    /**
     * Build a PCM16 WAV in memory.
     * @param junkSize bytes of an unknown chunk inserted before "fmt "
     * @param fmtExtra extra bytes appended to the "fmt " chunk
     */
    static function buildWav(samples:Array<Int>, channels:Int, sampleRate:Int,
                             junkSize:Int = 0, fmtExtra:Int = 0):Bytes
    {
        var fmtChunkSize = 16 + fmtExtra;
        var junkChunkSize = junkSize > 0 ? 8 + junkSize : 0;
        var dataSize = samples.length * 2;
        var total = 12 + junkChunkSize + (8 + fmtChunkSize) + (8 + dataSize);

        var b = Bytes.alloc(total);
        var pos = 0;

        writeTag(b, pos, 'RIFF'); pos += 4;
        b.setInt32(pos, total - 8); pos += 4;
        writeTag(b, pos, 'WAVE'); pos += 4;

        if (junkChunkSize > 0)
        {
            writeTag(b, pos, 'LIST'); pos += 4;
            b.setInt32(pos, junkSize); pos += 4;
            pos += junkSize; // zero-filled payload
        }

        writeTag(b, pos, 'fmt '); pos += 4;
        b.setInt32(pos, fmtChunkSize); pos += 4;
        b.setUInt16(pos, 1); pos += 2;              // PCM
        b.setUInt16(pos, channels); pos += 2;
        b.setInt32(pos, sampleRate); pos += 4;
        b.setInt32(pos, sampleRate * channels * 2); pos += 4; // byte rate
        b.setUInt16(pos, channels * 2); pos += 2;   // block align
        b.setUInt16(pos, 16); pos += 2;             // bits per sample
        pos += fmtExtra;

        writeTag(b, pos, 'data'); pos += 4;
        b.setInt32(pos, dataSize); pos += 4;
        for (s in samples)
        {
            b.setUInt16(pos, s & 0xFFFF);
            pos += 2;
        }

        return b;
    }

    static function writeTag(b:Bytes, pos:Int, tag:String):Void
    {
        for (i in 0...4)
            b.set(pos + i, tag.charCodeAt(i));
    }
}
