package mock;

/**
 * One fake drawable, as seen by L2DCore through the batch metadata buffer.
 */
class MockDrawable
{
    public var visible:Bool = true;
    public var renderOrder:Int = 0;
    public var opacity:Float = 1.0;
    public var textureIndex:Int = 0;
    public var blendMode:Int = 0;
    public var mulColor:Array<Float> = [1.0, 1.0, 1.0];
    public var scrColor:Array<Float> = [0.0, 0.0, 0.0];
    /** Drawable indices used as masks for this drawable. */
    public var masks:Array<Int> = [];
    public var invertedMask:Bool = false;

    public function new(?renderOrder:Int = 0) this.renderOrder = renderOrder;
}
