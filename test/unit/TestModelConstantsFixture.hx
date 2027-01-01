/**
 * Compile-time constants generated from fixtures/sample.model3.json by the
 * L2DModelConstants build macro. Compiling this class is itself part of the
 * test: identifier sanitization and de-duplication must not produce invalid
 * Haxe field names.
 *
 * The macro lives in a `#if macro` module, so it must be referenced with its
 * fully qualified name (same pattern as the demos).
 */
@:build(live2d.cubism.ext.L2DModelConstants.build('fixtures/sample.model3.json'))
class TestModelConstantsFixture {}
