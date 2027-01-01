package mock;

import haxe.io.Bytes;
import live2d.cubism.core.ICubismBridge;
import live2d.cubism.core.L2DModel;

/**
 * Headless ICubismBridge for unit tests.
 *
 * Emulates the pieces of live2d_capi that L2DCore touches during construction
 * and rendering: drawable metadata (in the real 48-byte record layout), a
 * trivial triangle per drawable, and the ABI layout probe. Everything else is
 * a harmless stub.
 *
 * `layoutOverride` lets a test report a deliberately wrong layout, which must
 * make L2DCore's ABI self-check throw.
 */
class MockCubismBridge implements ICubismBridge
{
    public static inline var RECORD_SIZE = 48;
    public static inline var VERT_COUNT = 3;
    public static inline var IDX_COUNT = 3;

    /** Fake drawables, rendered in array order unless renderOrder says otherwise. */
    public var drawables:Array<MockDrawable> = [];
    /** Texture paths handed back by getTexturePath. */
    public var texturePaths:Array<String> = [];
    /** When set, returned by getBatchMetadataLayout instead of the real layout. */
    public var layoutOverride:Null<Array<Int>> = null;

    public function new() {}

    /** Build a triangle drawable and append it to `drawables`. */
    public function addDrawable(?spec:MockDrawable):MockDrawable
    {
        var d = spec == null ? new MockDrawable() : spec;
        drawables.push(d);
        return d;
    }

    // ===== Framework =====

    public function frameworkStartUp():Void {}
    public function frameworkCleanUp():Void {}

    // ===== Lifecycle =====

    public function loadModel(dir:String, fileName:String):L2DModel
        return 1;

    public function releaseModel(model:L2DModel):Void {}

    // ===== Update =====

    public function update(model:L2DModel):Void {}
    public function setDeltaTime(dt:Float):Void {}

    // ===== Parameters =====

    public function getParameterCount(model:L2DModel):Int
        return 0;

    public function findParameterIndex(model:L2DModel, name:String):Int
        return -1;

    public function getParameterValue(model:L2DModel, index:Int):Float
        return 0;

    public function setParameterValue(model:L2DModel, index:Int, value:Float, weight:Float):Void {}

    // ===== Animation =====

    public function startMotion(model:L2DModel, group:String, no:Int, priority:Int):Int
        return 1;

    public function startRandomMotion(model:L2DModel, group:String, priority:Int):Int
        return 1;

    public function startMotionFile(model:L2DModel, path:String, priority:Int):Int
        return 1;

    public function isMotionFinished(model:L2DModel, handle:Int):Bool
        return true;

    public function stopAllMotions(model:L2DModel):Void {}

    // ===== Expression =====

    public function setExpression(model:L2DModel, expressionID:String):Void {}
    public function setRandomExpression(model:L2DModel):Void {}

    // ===== Interaction =====

    public function hitTest(model:L2DModel, areaName:String, x:Float, y:Float):Bool
        return false;

    public function setDragging(model:L2DModel, x:Float, y:Float):Void {}

    // ===== Drawable data =====

    public function getDrawableCount(model:L2DModel):Int
        return drawables.length;

    public function getDrawableVertexCount(model:L2DModel, i:Int):Int
        return VERT_COUNT;

    public function getDrawableVertexPositions(model:L2DModel, i:Int, out:Bytes):Void
    {
        // Unit triangle at the origin; Y is flipped into screen space by L2DCore.
        writeFloat(out, 0, 0.0);  writeFloat(out, 4, 0.0);
        writeFloat(out, 8, 1.0);  writeFloat(out, 12, 0.0);
        writeFloat(out, 16, 1.0); writeFloat(out, 20, 1.0);
    }

    public function getDrawableVertexUvs(model:L2DModel, i:Int, out:Bytes):Void
    {
        writeFloat(out, 0, 0.0);  writeFloat(out, 4, 0.0);
        writeFloat(out, 8, 1.0);  writeFloat(out, 12, 0.0);
        writeFloat(out, 16, 1.0); writeFloat(out, 20, 1.0);
    }

    public function getDrawableIndexCount(model:L2DModel, i:Int):Int
        return IDX_COUNT;

    public function getDrawableIndices(model:L2DModel, i:Int, out:Bytes):Void
    {
        out.setUInt16(0, 0);
        out.setUInt16(2, 1);
        out.setUInt16(4, 2);
    }

    // ===== Mask =====

    public function getDrawableMaskCount(model:L2DModel, i:Int):Int
        return drawables[i].masks.length;

    public function getDrawableMasks(model:L2DModel, i:Int, out:Bytes):Void
    {
        var masks = drawables[i].masks;
        for (n in 0...masks.length)
            out.setInt32(n * 4, masks[n]);
    }

    public function getDrawableInvertedMask(model:L2DModel, i:Int):Bool
        return drawables[i].invertedMask;

    // ===== Batch metadata =====

    public function getDrawableBatchMetadata(model:L2DModel, count:Int, out:Bytes):Void
    {
        for (i in 0...count)
        {
            if (i >= drawables.length) break;
            var d = drawables[i];
            var o = i * RECORD_SIZE;

            out.setInt32(o + 0, d.visible ? 1 : 0);
            out.setInt32(o + 4, d.renderOrder);
            out.setFloat(o + 8, d.opacity);
            out.setInt32(o + 12, d.textureIndex);
            out.setInt32(o + 16, d.blendMode);
            out.setFloat(o + 20, d.mulColor[0]);
            out.setFloat(o + 24, d.mulColor[1]);
            out.setFloat(o + 28, d.mulColor[2]);
            out.setFloat(o + 32, d.scrColor[0]);
            out.setFloat(o + 36, d.scrColor[1]);
            out.setFloat(o + 40, d.scrColor[2]);
            out.setInt32(o + 44, 1);
        }
    }

    /**
     * Return the real record layout, unless `layoutOverride` simulates drift.
     * Mirrors L2DBatchMeta in live2d_capi.cpp.
     */
    public function getBatchMetadataLayout(out:Bytes, bufLen:Int):Int
    {
        var layout = layoutOverride;
        if (layout == null)
        {
            layout = [1, RECORD_SIZE,
                      0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44,
                      12];
        }
        if (bufLen < layout.length) return 0;
        for (i in 0...layout.length)
            out.setInt32(i * 4, layout[i]);
        return layout.length;
    }

    // ===== Texture =====

    public function getTextureCount(model:L2DModel):Int
        return texturePaths.length;

    public function getTexturePath(model:L2DModel, i:Int):String
        return (i >= 0 && i < texturePaths.length) ? texturePaths[i] : '';

    // ===== Model info =====

    public function getCanvasWidth(model:L2DModel):Float
        return 2.0;

    public function getCanvasHeight(model:L2DModel):Float
        return 2.0;

    // ===== Framework behavior control =====

    public function setBreathEnabled(model:L2DModel, enabled:Bool):Void {}
    public function setEyeBlinkEnabled(model:L2DModel, enabled:Bool):Void {}
    public function setExpressionEnabled(model:L2DModel, enabled:Bool):Void {}
    public function setLookEnabled(model:L2DModel, enabled:Bool):Void {}
    public function setPhysicsEnabled(model:L2DModel, enabled:Bool):Void {}
    public function setLipSyncEnabled(model:L2DModel, enabled:Bool):Void {}
    public function setPoseEnabled(model:L2DModel, enabled:Bool):Void {}

    // ===== LipSync value =====

    public function setLipSyncValue(model:L2DModel, value:Float):Void {}

    // ===== Motion event polling =====

    public function pollMotionEvents(model:L2DModel, outBuf:Bytes, bufLen:Int):Int
        return 0;

    public function clearMotionEvents(model:L2DModel):Void {}

    // ===== Parts =====

    public function getPartCount(model:L2DModel):Int
        return 0;

    public function findPartIndex(model:L2DModel, name:String):Int
        return -1;

    public function getPartId(model:L2DModel, partIndex:Int):String
        return '';

    public function getPartOpacity(model:L2DModel, partIndex:Int):Float
        return 0;

    public function setPartOpacity(model:L2DModel, partIndex:Int, opacity:Float):Void {}

    // ===== Pose =====

    public function resetPose(model:L2DModel):Void {}

    // ===== Physics runtime tuning =====

    public function setPhysicsOptions(model:L2DModel, gravityX:Float, gravityY:Float, windX:Float, windY:Float):Void {}
    public function getPhysicsOptions(model:L2DModel, out:Bytes):Void {}
    public function resetPhysics(model:L2DModel):Void {}
    public function stabilizePhysics(model:L2DModel):Void {}

    // ===== Moc version checking =====

    public function getCoreVersion():Int
        return 6;

    public function getLatestMocVersion():Int
        return 5;

    public function hasMocConsistency(mocFilePath:String):Bool
        return true;

    // ===== Internal =====

    static inline function writeFloat(b:Bytes, pos:Int, v:Float):Void
        b.setFloat(pos, v);
}
