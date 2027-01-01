package mock;

import live2d.cubism.backend.IL2DRenderer;
import live2d.cubism.backend.L2DDisplayHandle;
import live2d.cubism.backend.L2DTextureHandle;

/**
 * Headless IL2DRenderer used by the unit tests.
 *
 * Everything that would touch the GPU is replaced by bookkeeping, so L2DCore's
 * batching / masking logic can be exercised on `--interp` without a window or
 * a native library. Draw calls are recorded rather than rendered.
 */
class MockRenderer implements IL2DRenderer
{
    /** Whether L2DCore should use the GPU shader mask path. */
    public var shaderMaskSupported:Bool = true;

    /** Number of drawShaderTexturedTriangles calls since the last reset. */
    public var shaderDrawCalls:Int = 0;
    /** Number of drawTexturedTriangles calls since the last reset. */
    public var texturedDrawCalls:Int = 0;
    /** Number of drawSolidTriangles calls since the last reset. */
    public var solidDrawCalls:Int = 0;
    /** Vertex counts of every shader draw call, in order. */
    public var shaderVertexCounts:Array<Int> = [];
    /** Vertex counts of every draw call (shader + plain), in order. */
    public var drawVertexCounts:Array<Int> = [];
    /** Blend values applied through setBlendMode before each shader draw. */
    public var shaderBlendModes:Array<Int> = [];
    /** Display objects created so far. */
    public var createdObjects:Int = 0;
    /** Display objects made visible since the last reset. */
    public var visibleObjects:Int = 0;

    static var nextObjectId:Int = 0;
    static var nextTextureId:Int = 0;

    public function new() {}

    public function resetRecords():Void
    {
        shaderDrawCalls = 0;
        texturedDrawCalls = 0;
        solidDrawCalls = 0;
        shaderVertexCounts = [];
        drawVertexCounts = [];
        shaderBlendModes = [];
        visibleObjects = 0;
    }

    // ===== Texture management =====

    public function loadTexture(path:String):L2DTextureHandle
        return {id: nextTextureId++, path: path};

    public function destroyTexture(tex:L2DTextureHandle):Void {}

    // ===== Display object management =====

    public function createContainer():L2DDisplayHandle
        return newDisplay();

    public function destroyContainer():Void {}

    public function createDisplayObject():L2DDisplayHandle
    {
        createdObjects++;
        return newDisplay();
    }

    public function resetDisplayObject(obj:L2DDisplayHandle):Void {}

    public function setVisible(obj:L2DDisplayHandle, visible:Bool):Void
    {
        if (visible) visibleObjects++;
    }

    public function setAlpha(obj:L2DDisplayHandle, alpha:Float):Void {}

    public function setBlendMode(obj:L2DDisplayHandle, blendValue:Int):Void
    {
        currentBlend = blendValue;
    }

    public function setColorTransform(obj:L2DDisplayHandle,
        mulR:Float, mulG:Float, mulB:Float, mulA:Float,
        addR:Float, addG:Float, addB:Float, addA:Float):Void {}

    public function resetColorTransform(obj:L2DDisplayHandle):Void {}

    public function setMask(obj:L2DDisplayHandle, mask:L2DDisplayHandle, ?isInverted:Bool = false):Void {}

    public function clearMask(obj:L2DDisplayHandle):Void {}

    public function getFallbackMaskTexture(obj:L2DDisplayHandle):L2DTextureHandle
        return null;

    public function setFallbackMaskDimensions(minX:Float, minY:Float, width:Float, height:Float):Void {}

    public function supportsShaderMask():Bool
        return shaderMaskSupported;

    public function renderMaskToBitmapData(
        maskShapes:Array<{groupIndex:Int, channelFlag:Array<Float>,
                          vertices:Array<Array<Float>>, indices:Array<Array<Int>>}>,
        width:Int, height:Int, offsetX:Float, offsetY:Float
    ):L2DTextureHandle
        return {id: nextTextureId++, path: '<mask-rt>'};

    public function drawShaderTexturedTriangles(obj:L2DDisplayHandle,
        texture:L2DTextureHandle,
        vertices:Array<Float>, uvs:Array<Float>, indices:Array<Int>,
        ?maskTexture:L2DTextureHandle,
        ?channelFlag:Array<Float>,
        ?maskOffset:Array<Float>, ?maskScale:Array<Float>,
        ?isInverted:Bool,
        ?mulColor:Array<Float>,
        ?scrColor:Array<Float>,
        ?opacity:Float):Void
    {
        shaderDrawCalls++;
        shaderVertexCounts.push(Std.int(vertices.length / 2));
        drawVertexCounts.push(Std.int(vertices.length / 2));
        shaderBlendModes.push(currentBlend);
    }

    // ===== Drawing =====

    public function drawTexturedTriangles(obj:L2DDisplayHandle,
        texture:L2DTextureHandle,
        vertices:Array<Float>, uvs:Array<Float>, indices:Array<Int>):Void
    {
        texturedDrawCalls++;
        drawVertexCounts.push(Std.int(vertices.length / 2));
    }

    public function drawSolidTriangles(obj:L2DDisplayHandle,
        vertices:Array<Float>, indices:Array<Int>):Void
        solidDrawCalls++;

    // ===== Display list =====

    public function setChildIndex(child:L2DDisplayHandle, index:Int):Void {}

    public function getObjectId(obj:L2DDisplayHandle):Int
    {
        var o:Dynamic = obj;
        return o.id;
    }

    public function getContainer():L2DDisplayHandle
        return container;

    // ===== Internal =====

    var currentBlend:Int = 0;
    var container:L2DDisplayHandle;

    inline function newDisplay():L2DDisplayHandle
    {
        var obj = {id: nextObjectId++};
        if (container == null) container = obj;
        return obj;
    }
}
