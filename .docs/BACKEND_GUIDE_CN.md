# 后端开发指南

> 本文为 [`BACKEND_GUIDE.md`](BACKEND_GUIDE.md) 的中文译本。两者内容应对应维护，如出现不一致，以英文原版为准。

本指南说明如何为 live2d-haxe 新增一个渲染后端或原生桥后端。

## 概述

新增一个后端需要实现两个接口：

1. **ICubismBridge** —— 如果你的目标平台使用不同的原生库加载方式
2. **IL2DRenderer** —— 如果你的目标平台使用不同的渲染框架

然后创建一个框架集成类，把 `L2DCore` 包装进你的游戏框架生命周期。

## 第 1 步：实现 ICubismBridge（按需）

仅当你的目标平台不是 Windows 上的 hxcpp 时才需要。在 `live2d.cubism.core.bridge` 中创建类：

```haxe
package live2d.cubism.core.bridge;

#if your_target_flag

import haxe.io.Bytes;
import live2d.cubism.core.ICubismBridge;
import live2d.cubism.core.L2DModel;

class HxcppLinuxBridge implements ICubismBridge
{
    public function new() {}

    public function frameworkStartUp():Void
    {
        // 通过 dlopen/dlsym 加载 live2d_capi.so
        // ...
    }

    // 实现全部方法...
}

#end
```

在 `CubismAPI.getBridge()` 中注册它：

```haxe
#if your_target_flag
_bridge = new HxcppLinuxBridge();
#end
```

### 桥实现的关键注意事项

- **DLL 加载**：使用平台自己的动态库 API（Linux/macOS 用 `dlopen`，Windows 用 `LoadLibrary`）
- **函数指针**：在加载时缓存全部函数指针以提升性能
- **字符串转换**：hxcpp 上 Haxe `String.utf8_str()` 提供 UTF-8 C 字符串
- **Bytes 输出**：用 `out->b.mPtr->GetBase()` 获取 `haxe.io.Bytes` 的裸指针
- **模型句柄**：`L2DModel` 是 `abstract L2DModel(cpp.Int64)`，通过 `cast(value, cpp.Int64)` 转型
- **批量元数据**：`getDrawableBatchMetadata()` 返回每个 drawable 48 字节的 `Bytes` 缓冲。记录布局只在 C++ 侧定义一次（`L2DBatchMeta` + `static_assert`），由 `L2DCore` 的 `META_OFF_*` 常量镜像。`getBatchMetadataLayout()` 让 Haxe 侧在加载模型时校验这两份拷贝，不一致就抛出逐字段差异，而不是静默读错位数据 —— 修改记录时请同时更新两侧并递增 `L2D_BATCH_METADATA_ABI`
- **框架行为控制**（v0.5+）：7 个 `setXxxEnabled(model, enabled)` 方法，覆盖 Breath/EyeBlink/Expression/Look/Physics/LipSync/Pose，另有 `setLipSyncValue(model, value)` 用于外部音频输入
- **Moc 版本检查**（v0.5+）：`getCoreVersion()`、`getLatestMocVersion()`、`hasMocConsistency(path)` —— 静态方法，无需模型句柄
- **方法总数**：46 个（框架生命周期 2 + 模型生命周期 2 + 更新 2 + 参数 4 + 动画 3 + 表情 2 + 交互 2 + drawable 12 + 遮罩 4 + 批量 1 + 纹理 2 + 模型信息 2 + 行为控制 7 + lip sync 值 1 + 版本检查 3 - 1 个不属于接口的 getBridge；v1.2 起另加 `getBatchMetadataLayout` 共 47）

## 第 2 步：实现 IL2DRenderer

在 `live2d.cubism.backend.yourframework` 中创建类：

```haxe
package live2d.cubism.backend.yourframework;

#if your_framework_flag

import live2d.cubism.backend.IL2DRenderer;
import live2d.cubism.backend.L2DDisplayHandle;
import live2d.cubism.backend.L2DTextureHandle;

class YourRenderer implements IL2DRenderer
{
    public function new() {}

    // 实现全部方法...
}

#end
```

### 逐方法说明

#### 纹理管理

**`loadTexture(path:String):L2DTextureHandle`**
- 从给定路径加载图片文件
- 返回不透明句柄（把你的框架纹理类型包装为 `L2DTextureHandle`）
- 示例：`return h2d.Tile.fromBitmap(hxd.Res.load(path).toBitmap());`

**`destroyTexture(tex:L2DTextureHandle):Void`**
- 释放纹理资源
- 把 `tex` 转回你的纹理类型：`var t:MyTexture = cast tex;`

#### 显示对象管理

**`createContainer():L2DDisplayHandle`**
- 创建承载全部子显示对象的根容器
- 这个对象会被加入游戏框架的场景/舞台
- 每个 `L2DCore` 实例调用一次

**`destroyContainer():Void`**
- 从场景中移除容器及其全部子对象

**`createDisplayObject():L2DDisplayHandle`**
- 创建一个可复用的显示对象（相当于 OpenFL 的 Sprite）
- 把它加入容器
- 初始不可见（`visible = false`）

**`resetDisplayObject(obj:L2DDisplayHandle):Void`**
- 清空已绘制图形
- 复位：`visible = false`、`alpha = 1.0`、`blendMode = Normal`、`colorTransform = identity`、`mask = null`
- 每帧渲染前调用

#### 显示属性

**`setBlendMode(obj, blendValue:Int)`**
- `blendValue` 是 Live2D 的原始取值：
  - `0` = Normal
  - `1` = AddCompatible
  - `2` = MultiplyCompatible
  - `3` = Add
  - `6` = Multiply
  - `10` = Screen
- 映射到你框架的混合模式

**`setColorTransform(obj, mulR, mulG, mulB, mulA, addR, addG, addB, addA)`**
- 乘数范围 [0,1]，偏移范围 [0,255]
- 最终颜色 = `原始值 * 乘数 + 偏移 / 255`
- 仅回退路径（非着色器）使用
- Live2D 对应关系：`multiplier = multiplyColor * (1 - screenColor)`，`offset = screenColor * 255`

**`setMask(obj, mask)` / `clearMask(obj)`**
- 设置/移除遮罩显示对象
- 仅回退路径（非着色器）使用
- 如果你的框架支持 alpha 遮罩，直接把 mask 用作遮罩即可
- 如果使用模板缓冲，则遮罩写模板、目标读模板

#### 着色器渲染（GPU 路径）

**`supportsShaderMask():Bool`**
- 返回 `true` 表示你的渲染器支持 GPU 着色器级的遮罩/颜色/透明度
- 为 `true` 时 `L2DCore` 走着色器路径以获得最大合批能力
- 为 `false` 时回退到 Sprite.mask + ColorTransform 路径

**`renderMaskToBitmapData(maskShapes, width, height, offsetX, offsetY):L2DTextureHandle`**
- 把遮罩形状渲染到离屏纹理，供 GPU 着色器采样
- `maskShapes` 是 `{groupIndex, channelFlag, vertices, indices}` 的数组
  - `groupIndex`（0-2）：属于哪个遮罩组
  - `channelFlag`（`Array<Float>`，4 个元素）：RGBA 通道选择器 —— 红 `[1,0,0,0]`、绿 `[0,1,0,0]`、蓝 `[0,0,1,0]`
  - `vertices`：顶点数组的数组（每个 drawable 一组顶点位置）
  - `indices`：索引数组的数组（每个 drawable 一组三角形索引）
- 最多 3 个遮罩组打包进单张纹理的 RGB 通道
- 返回渲染好的遮罩纹理的不透明句柄
- `width`/`height` 通常是画布尺寸的 1/4
- `offsetX`/`offsetY` 把顶点位置平移到遮罩纹理的坐标空间

**`drawShaderTexturedTriangles(obj, texture, vertices, uvs, indices, ?maskTexture, ?channelFlag, ?maskOffset, ?maskScale, ?isInverted, ?mulColor, ?scrColor, ?opacity):Void`**
- GPU 着色器路径的核心渲染调用
- 所有数据都已预处理（屏幕空间坐标、UV 已翻转）
- 可选参数对应着色器特性：
  - `maskTexture`：来自 `renderMaskToBitmapData` 的离屏遮罩纹理
  - `channelFlag`：RGB 通道选择器 `[1,0,0,0]`、`[0,1,0,0]` 或 `[0,0,1,0]`
  - `maskOffset`/`maskScale`：把遮罩 UV 从屏幕空间变换到遮罩纹理坐标
  - `isInverted`：遮罩是否反转
  - `mulColor`：正片叠底颜色 `[R, G, B]`（在 Multiply 混合模式下应用）
  - `scrColor`：滤色颜色 `[R, G, B]`（在 Screen 混合模式下应用）
  - `opacity`：逐 drawable 透明度（0..1），以 RGBA 缩放方式应用

**`getObjectId(obj:L2DDisplayHandle):Int`**
- 返回显示对象的唯一整数 ID
- 用于脏标记（跳过重复的 reset）

#### 绘制（回退路径）

**`drawTexturedTriangles(obj, texture, vertices, uvs, indices)`**
- 回退路径渲染调用（无着色器）
- 所有数据都已预处理：
  - `vertices`：屏幕空间 x,y 对（已完成缩放、平移、Y 翻转）
  - `uvs`：纹理坐标（V 已翻转：`1.0 - originalV`）
  - `indices`：三角形索引（已按合批需要调整）

**`drawSolidTriangles(obj, vertices, indices)`**
- 绘制纯白填充三角形（回退路径中用于遮罩形状）
- 不需要纹理或 UV 数据

#### 显示列表

**`setChildIndex(child, index)`**
- 设置子对象在容器内的 z 序
- 索引越小越先渲染（越靠后）
- 每帧调用以保证渲染顺序正确

**`getContainer():L2DDisplayHandle`**
- 返回 `createContainer()` 创建的根容器

## 第 3 步：创建框架集成

创建一个包装类，把 `L2DCore` 适配到你的游戏框架生命周期：

```haxe
package live2d.cubism.yourframework;

#if your_framework_flag

class L2DYourFrameworkObject extends YourFrameworkBaseClass
{
    public var core:L2DCore;

    public function new(dir:String, fileName:String)
    {
        super();
        var renderer = new YourRenderer();
        core = new L2DCore(dir, fileName, renderer);
    }

    // 生命周期钩子
    public function updateLogic(dt:Float) { core.update(dt); }
    public function renderModel() { core.render(); }

    // 转发便捷 API
    public function startMotion(g, n, p) return core.startMotion(g, n, p);
    // ...
}

#end
```

## 参考实现

### OpenFLRenderer（live2d.cubism.backend.openfl）

`OpenFLRenderer` 是主要的参考实现。要点：

- **GPU 着色器路径**：`CubismRendererShader`（继承 `GraphicsShader`）通过片元着色器 uniform 处理遮罩采样、正片叠底/滤色混合、逐 drawable 透明度。使用 `@:glFragmentBody` 注入自定义 GLSL。
- **纹理注入**：构造函数接受 `textureLoader`、`textureDestroyer`、`textureToBitmapData` 三个函数，使同一个渲染器同时适配纯 `BitmapData` 与 Flixel 的 `FlxGraphic`
- **Array 转 Vector**：`Vector.ofArray()` 把 Haxe `Array<Float>` 转成 `drawTriangles()` 需要的 `Vector<Float>`
- **混合模式映射**：简单的 switch，把 Live2D 取值映射到 `openfl.display.BlendMode` 枚举
- **自动回退**：`supportsShaderMask()` 返回 `true`；用户可设置 `useShaderMask = false` 强制回退到 `Sprite.mask` + `ColorTransform`
- **预乘 alpha**：OpenFL 使用预乘 alpha 混合（`One, OneMinusSrcAlpha`）。逐 drawable 透明度按 RGBA 缩放应用：`gl_FragColor *= u_opacity`。

### HeapsRenderer（live2d.cubism.backend.heaps）

`HeapsRenderer` 是第二个参考实现（v0.7.0+，仅 HL 目标）。要点：

- **GPU 着色器路径**：`CubismHeapsShader`（继承 `hxsl.Shader`，priority=200）在 `Base2d.fragment()`（priority=100）之前运行，修改共享的 `pixelColor` 变量，随后 Base2d 写出 `output.color = pixelColor`。遮罩、正片叠底/滤色、逐 drawable 透明度由 uniform 开关控制（`u_useMask`、`u_useColor`、`u_opacity`）。
- **网格渲染**：`L2DMeshDrawable` 继承 `h2d.Drawable`，包装一个 `MeshPrimitive`（继承 `h3d.prim.Primitive`），顶点格式为 8 float 的 RawFormat（x, y, u, v, r, g, b, a）。每帧流程：`updateMesh()` → `primitive.flush()`（重新分配 GPU 缓冲） → `ctx.beginDrawObject(this, texture)` → `primitive.render(engine)`。
- **纹理加载**：使用 `format.png.Reader`（纯 Haxe PNG 解码器，不依赖 `fmt.hdll`）→ `h3d.mat.Texture.fromPixels`，过滤方式为 `Filter.Linear`。
- **Mask RT**：`renderMaskToBitmapData()` 分配一张带 `[Target]` 标志的 `h3d.mat.Texture`，然后用 `RenderContext.pushTarget(maskRT)` / `popTarget()` 渲染遮罩形状。一个专用的 `maskDrawable`（不在场景图中）配合 `CubismMaskShader`（纯色填充）把每个遮罩组渲染到其分配的 RGB 通道（组 0/1/2 分别对应 R/G/B）。顶点从屏幕空间转到 RT 局部坐标的方式是减去 `offsetX`/`offsetY`；Y 轴翻转由 `pushTarget` 的视图矩阵自动处理（`viewD = 2/height`，正值）。
- **混合模式差异（关键）**：Heaps 的 `BlendMode.Alpha` 使用**非预乘** alpha 混合（`SrcAlpha, OneMinusSrcAlpha`），与 OpenFL 的预乘（`One, OneMinusSrcAlpha`）不同。逐 drawable 透明度必须按**只缩放 alpha** 应用（`pixelColor.a *= u_opacity`），不能用 RGBA 缩放。RGBA 缩放会导致混合阶段再次乘以 `SrcAlpha`，画面变暗。遮罩同理：`pixelColor.a *= maskVal`（而不是 `pixelColor.rgb *= maskVal`）。
- **hxsl 优先级排序**：着色器按 priority 降序排序（`haxe.ds.ArraySort.sort(shaderDatas, function(s1, s2) return s2.p - s1.p)`）。优先级越高越先执行。`CubismHeapsShader` 用 priority=200 抢在 `Base2d`（priority=100）之前，从而能在 Base2d 写出 `output.color` 之前修改 `pixelColor`。
- **u_maskTexture 必须始终绑定**：`@param var u_maskTexture : Sampler2D` 即使 `u_useMask=0` 也需要有效纹理绑定。因此在 `createDisplayObject`、`drawShaderTexturedTriangles` 的两个分支、以及 `drawTexturedTriangles` 中都绑定了 1x1 白色纹理（`Texture.fromColor(0xFFFFFFFF)`）作为默认值。
- **无回退路径**：`supportsShaderMask()` 返回 `true`；非着色器路径（`drawTexturedTriangles`）仍可用，但 `setMask`/`clearMask`/`drawSolidTriangles` 为空实现（仅支持着色器路径）。v0.7.0 未实现 `useShaderMask=false` 时等价于 `Sprite.mask` 的回退方案。

## 性能说明

- L2DCore 预分配显示对象池（32 个 batch + 16 个 mask 对象）
- `resetDisplayObject` 只对可见池对象调用 —— 未使用的对象直接跳过
- 着色器路径下 `drawShaderTexturedTriangles` 每帧约调用 18 次（合批之后）
- 批量 FFI 元数据 API：每帧 1 次原生调用，替代约 1400 次逐 drawable 调用
- UV 与索引在构造期缓存（运行时 0 次 FFI）；顶点位置带脏标记缓存
- 每次 draw call 的顶点数据量：通常 50–500 个顶点

## HashLink 后端说明

HL 目标需要 `.hdll` 原生扩展（C shim），因为 HL 不能在 Haxe 代码里使用 `untyped __cpp__()` 或直接调用 `LoadLibraryA`。

### 架构

```
Haxe（@:hlNative）  →  live2d_hl.hdll  →  live2d_capi.dll  →  Live2DCubismCore.dll
    HL 虚拟机加载        动态加载           C API 桥             Live2D SDK Core
```

### 类型映射（HL ↔ C）

| Haxe 类型 | HL C 类型 | C API 类型 | 说明 |
|-----------|-----------|------------|-------|
| `hl.I64` | `_I64` / `int64_t` | `void*`（指针） | 模型句柄，M()/P() 辅助函数 |
| `hl.Bytes` | `_BYTES` / `vbyte*` | `const char*` / `float*` / `int*` | 字符串输入、字节缓冲 |
| `Int` | `_I32` | `int` | 计数、索引 |
| `Float` | `_F64` | `float`（转型） | 增量时间、坐标 |
| `Bool` | `_BOOL` | `bool` | 可见性、标志位 |

### 与 HxcppWindowsBridge 的关键差异

1. **字符串处理**：cpp 用 `str.utf8_str()`，HL 输入用 `hl.Bytes.fromUTF8(str)`，输出用扫描空终止符 + `getString()`
2. **Bytes 访问**：cpp 用 `out->b.mPtr->GetBase()`，HL 用 `@:privateAccess out.b`
3. **函数加载**：cpp 用 `@:cppFileCode` 内联 C，HL 用 .hdll 的 `HL_PRIM`/`DEFINE_PRIM` 宏
4. **浮点精度**：HL 传 `_F64`（double），.hdll 在调用 C API 前转成 `float`

### 构建 .hdll

```bash
cd dev/native
cmake -B build -DCUBISM_ROOT=/path/to/CubismSdkForNative-5-r.5 -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release --target live2d_hl
```

产物：`dev/lib/win/live2d_hl.hdll`

### 以 HL 目标运行

```bash
cd dev/test
lime test hl
```

HL 输出目录中必需的 DLL/HDLL：
- `live2d_hl.hdll` —— HL 原生扩展（由 HL 虚拟机加载）
- `live2d_capi.dll` —— C API 桥（由 .hdll 通过 LoadLibraryA 加载）
- `Live2DCubismCore.dll` —— Live2D SDK Core（live2d_capi.dll 的依赖）
- `libhl.dll` —— HL 运行时（由 Lime 从模板自动提供）

### Lime 版本兼容性

.hdll 使用 Lime 的 HL SDK 中的 `hl.h` 头文件与 `libhl.lib` 编译。由于我们的 .hdll 只使用 `HL_PRIM`/`DEFINE_PRIM` 宏（类型定义与符号导出声明），运行时并不调用任何 `hl_*` 函数，因此用某个 Lime 版本 SDK 编译出的 .hdll 可兼容任意 HL 运行时版本：

| 用此版本编译 | 运行时版本 | 是否兼容 |
|-------------|----------|---------|
| Lime 8.3.0 HL SDK | Lime 8.3.0 运行时 | 是 |
| Lime 8.3.0 HL SDK | 8.0.1 运行时 | 是 |
| Lime 8.0.1 HL SDK* | Lime 8.0.1 运行时 | 是 |

\* Lime 8.0.1 不含 `include/hl.h`；CMake 会自动探测 Lime 8.3.0 的头文件用于编译。

CMake 自动探测顺序：`lime/8,3,0` → `lime/8,0,1`（取第一个含 `include/hl.h` 的）。可用 `-DHL_ROOT=path` 覆盖。
