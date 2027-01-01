# 架构说明

> 本文为 [`ARCHITECTURE.md`](ARCHITECTURE.md) 的中文译本。两者内容应对应维护，如出现不一致，以英文原版为准。

## 概述

live2d-haxe 采用 **CalcOnly** 架构：C++ 原生层负责全部计算（物理、动画、姿态、表情等），Haxe 层负责全部渲染。这种分离让核心逻辑与平台无关。

## 五层架构

```
┌─────────────────────────────────────────────────────┐
│  扩展层（v0.8+，v1.0 扩充）                            │
│  L2DMotionQueue · L2DLookAt · L2DLipSync            │  可选、可组合的工具
│  L2DEventDispatcher · L2DModelConstants              │  纯 Haxe，只依赖 L2DCore
│  L2DAudioSourceBase + 3 个后端 AudioSource            │  v1.0：LipSync 后端特化
│  L2DHeapsObject：热重载 · 滤镜链 · physicsTuner        │  v1.0：Heaps DX 组合
├─────────────────────────────────────────────────────┤
│  框架集成层                                           │
│  L2DFlixelComponent / L2DHeapsObject / ...          │  适配具体游戏框架
├─────────────────────────────────────────────────────┤
│  核心逻辑层                                           │
│  L2DCore                                             │  与平台无关：批构建、
│                                                      │  遮罩分组、渲染编排
├─────────────────────────────────────────────────────┤
│  后端接口层                                           │
│  IL2DRenderer  ·  ICubismBridge                     │  渲染与原生访问的契约
├─────────────────────────────────────────────────────┤
│  后端实现层                                           │
│  OpenFLRenderer · HeapsRenderer · HxcppWindowsBridge │  平台相关代码
│                      · HlWindowsBridge               │
└─────────────────────────────────────────────────────┘
```

## 包结构

```
live2d.cubism
├── ext/                     # 扩展层（v0.8+）—— 跨后端工具
│   ├── L2DEvent.hx          # 事件枚举（7 种，含 MotionUserData）
│   ├── L2DEventDispatcher.hx  # 带 token 退订的类型化回调分发器
│   ├── L2DMotionQueue.hx    # 动作优先级队列 + 空闲恢复
│   ├── L2DLookAt.hx         # 阻尼平滑的鼠标 → 头/眼跟随
│   ├── L2DLipSync.hx        # 音频驱动的口型同步（含 attack/release）
│   ├── IL2DAudioSource.hx   # 音频振幅接口
│   ├── L2DCallbackAudioSource.hx  # 基于回调的 IL2DAudioSource
│   ├── L2DWavFileAudioSource.hx   # 纯 Haxe WAV 解码 + RMS（#if sys）
│   ├── L2DAudioSourceBase.hx      # 各后端 AudioSource 的共享基类（v1.0）
│   ├── L2DModelConstants.hx # @:build 宏：model3.json → 编译期常量
│   ├── IL2DInputAdapter.hx  # 输入适配器接口
│   ├── L2DPartHandle.hx     # 支持链式 DSL 的部件句柄
│   ├── L2DParts.hx          # 部件透明度链式 DSL + 补间（v0.9）
│   ├── L2DPhysicsTuner.hx   # 运行时物理参数调优（v1.0）
│   ├── L2DVTuberModel.hx    # VTube Studio 模型适配器（#if sys）
│   ├── L2DDebugOverlay.hx   # 调试叠层抽象基类（v0.9）
│   ├── L2DPerfPanel.hx      # 性能面板抽象基类（v1.1）
│   ├── openfl/
│   │   ├── L2DOpenFLInputAdapter.hx   # MouseEvent 适配器（#if openfl）
│   │   ├── L2DOpenFLAudioSource.hx    # 基于 SoundChannel 的 AudioSource（v1.0）
│   │   ├── L2DOpenFLDebugOverlay.hx   # OpenFL 调试叠层实现（v0.9）
│   │   └── L2DOpenFLPerfPanel.hx      # OpenFL 性能面板实现（v1.1）
│   ├── flixel/
│   │   ├── L2DFlixelInputAdapter.hx   # FlxG.mouse 轮询适配器（#if flixel）
│   │   ├── L2DFlixelAudioSource.hx    # 基于 FlxSound 的 AudioSource（v1.0）
│   │   └── L2DFlixelPerfPanel.hx      # Flixel 性能面板实现（v1.1）
│   └── heaps/
│       ├── L2DHeapsInputAdapter.hx    # hxd.Stage 事件适配器（#if heaps）
│       ├── L2DHeapsAudioSource.hx     # 基于 hxd.snd.Channel 的 AudioSource（v1.0）
│       ├── L2DHeapsDebugOverlay.hx    # Heaps 调试叠层实现（v0.9）
│       └── L2DHeapsPerfPanel.hx       # Heaps 性能面板实现（v1.1）
├── core/                    # 与平台无关的核心
│   ├── L2DModel.hx          # 模型句柄类型（#if cpp）
│   ├── ICubismBridge.hx     # 原生桥接口（46 个方法）
│   ├── CubismAPI.hx         # 静态 API 门面
│   └── bridge/
│       ├── HxcppWindowsBridge.hx  # hxcpp + Windows（#if cpp）
│       └── HlWindowsBridge.hx     # HashLink + Windows（#if hl）
├── backend/                 # 渲染抽象
│   ├── IL2DRenderer.hx      # 渲染器接口
│   ├── L2DTextureHandle.hx  # 不透明纹理句柄
│   ├── L2DDisplayHandle.hx  # 不透明显示对象句柄
│   ├── openfl/
│   │   ├── OpenFLRenderer.hx      # OpenFL 实现（#if openfl）
│   │   └── CubismRendererShader.hx  # 统一 GPU 着色器（#if openfl）
│   └── heaps/
│       ├── HeapsRenderer.hx       # Heaps 实现（#if heaps）
│       ├── L2DMeshDrawable.hx     # h2d.Drawable 网格包装（#if heaps）
│       ├── L2DHeapsMaskRTCache.hx # Mask RT 池（每个并发模型一个）（v1.0）
│       ├── CubismHeapsShader.hx   # 遮罩 + 颜色 + 透明度着色器（#if heaps）
│       └── CubismMaskShader.hx    # 用于 mask RT 的纯色填充着色器（#if heaps）
├── flixel/                  # Flixel 框架集成
│   ├── L2DFlixelComponent.hx  # FlxBasic 包装（#if flixel）
│   └── L2DFlixelManager.hx    # 带缓存的静态管理器（#if flixel）
├── heaps/                   # Heaps 框架集成
│   └── L2DHeapsObject.hx      # h2d.Object 包装（#if heaps）
├── L2DCore.hx               # 核心逻辑（与平台无关）
├── L2DLog.hx                # 按级别过滤的库日志（默认只输出错误）
├── L2DModel.hx              # typedef → core.L2DModel
└── L2DManager.hx            # typedef → flixel.L2DFlixelManager
```

## 关键接口

### ICubismBridge

把原生 C API 的访问抽象出来。每个平台/目标各自提供实现，负责加载并调用原生库。

**方法**：46 个函数，对应 C API 契约 —— 框架生命周期、模型生命周期、更新、参数、动画、表情、交互、drawable 数据、遮罩、纹理、模型信息、框架行为控制（7 个 enabled + lip sync 值）、moc 版本检查（3 个）。

> 注：v1.2 新增 `getBatchMetadataLayout()`，用于批量元数据 ABI 自检，当前总数 47。

**当前实现**：
- `HxcppWindowsBridge` —— Windows 上使用 `GetProcAddress`/`LoadLibraryA`（#if cpp）
- `HlWindowsBridge` —— Windows 上使用 `@:hlNative` 绑定到 .hdll shim（#if hl）

### IL2DRenderer

把渲染后端抽象出来。`L2DCore` 计算"画什么"，调用 `IL2DRenderer` 决定"怎么画"。

**方法分类**：
- **纹理管理**：`loadTexture`、`destroyTexture`
- **显示对象生命周期**：`createContainer`、`createDisplayObject`、`resetDisplayObject`
- **显示属性**：`setVisible`、`setAlpha`、`setBlendMode`、`setColorTransform`、`resetColorTransform`、`setMask`、`clearMask`
- **着色器渲染**：`supportsShaderMask`、`renderMaskToBitmapData`、`drawShaderTexturedTriangles`
- **绘制**：`drawTexturedTriangles`、`drawSolidTriangles`
- **显示列表**：`setChildIndex`、`getObjectId`、`getContainer`

**当前实现**：
- `OpenFLRenderer` —— 使用 `Sprite.graphics.drawTriangles()`，配合 `CubismRendererShader` 在 GPU 上处理遮罩/颜色/透明度（#if openfl）
- `HeapsRenderer` —— 使用 `h2d.Drawable` + `h3d.prim.Primitive`，配合 `CubismHeapsShader`（hxsl）在 GPU 上处理遮罩/颜色/透明度（#if heaps，仅 HL 目标）

**两条渲染路径**：
1. **着色器路径**（`supportsShaderMask()` 返回 true 时的默认路径）：使用 `beginShaderFill(CubismRendererShader)` + `drawTriangles`。遮罩、正片叠底/滤色、透明度都由片元着色器 uniform 处理。所有 drawable 无论颜色/透明度都能合批。
2. **回退路径**：使用 `beginBitmapFill` + `drawTriangles` + `ColorTransform` + `Sprite.mask`。颜色非默认或透明度非满的 drawable 无法合批。

## 数据流

```
C API（live2d_capi.dll）
    ↓ ICubismBridge（1 次批量元数据调用 + 若干顶点数据调用）
L2DCore
    ├── 通过批量 API 读取全部 drawable 元数据（1 次 FFI 调用）
    ├── 构造期缓存 UV/索引（运行时 0 次 FFI）
    ├── 缓存顶点位置并带脏标记（只更新变化的 drawable）
    ├── 变换顶点：屏幕空间坐标、UV 翻转
    ├── 构建批次（按 纹理+混合+遮罩+颜色+透明度 分组）
    ├── 预计算遮罩组（渲染到离屏 BitmapData，RGB 通道打包）
    └── 调用 IL2DRenderer 方法
        ↓
    OpenFLRenderer（或 HeapsRenderer 等）
        ├── 着色器路径：beginShaderFill + drawTriangles + 着色器 uniform
        │   ├── 遮罩：u_maskTex 采样 + u_channelFlag
        │   ├── 颜色：u_mulColor / u_scrColor（按混合模式条件启用）
        │   └── 透明度：u_opacity（预乘 alpha 时按 RGBA 缩放 / 非预乘时只缩 alpha）
        ├── 回退路径：beginBitmapFill + drawTriangles + ColorTransform + Sprite.mask
        └── 用 Sprite 池管理显示列表顺序
```

## 关键设计决策

1. **基于接口的抽象** 而非条件编译 —— 更易扩展、测试和维护
2. **不透明句柄**（`L2DTextureHandle`、`L2DDisplayHandle` 为 `abstract Dynamic`）—— 编译期类型安全，运行时零开销
3. **纹理加载注入** —— `OpenFLRenderer` 接受 `textureLoader`/`textureDestroyer` 函数，无需子类化即可同时支持纯 OpenFL 与 Flixel 场景
4. **所有顶点变换都在 L2DCore 完成** —— 渲染器只接收变换好的屏幕空间数据，不需要了解坐标系
5. **GPU 着色器优先 + 自动回退** —— `CubismRendererShader` 在片元着色器里处理遮罩/颜色/透明度以获得最大合批；着色器不可用或模型超过 3 个遮罩组时回退到 `Sprite.mask`
6. **批量 FFI 元数据** —— 单次 C API 调用返回全部 drawable 元数据（48 字节/drawable），把每帧 FFI 调用从约 4000 次降到约 10 次
7. **向后兼容** —— `L2DManager` 与 `L2DModel` 的 typedef 让既有 import 继续可用；`L2DComponent` 和 `L2D` 已在 v0.5 作为破坏性变更移除
8. **手动管理 updater** —— 7 个框架行为更新器（Breath、EyeBlink、Expression、Look、Physics、LipSync、Pose）以成员指针方式保存而非注册到 `_updateScheduler`，从而支持在 Haxe 侧逐模块启用/禁用
9. **Moc 版本检查** —— `hasMocConsistency()` 在加载前用当前 Core 校验 moc3 文件，避免不兼容模型静默崩溃
10. **双目标原生桥** —— cpp 目标使用内联 `untyped __cpp__()` + `@:cppFileCode` 来加载 DLL；HL 目标使用 `.hdll` 原生扩展 + `@:hlNative` 绑定，但共享同一份 `ICubismBridge` 接口契约。两者运行时都委托给同一个 `live2d_capi.dll`
11. **Heaps 后端（v0.7.0）** —— `HeapsRenderer` 在 HL 目标上实现 `IL2DRenderer`，使用 `h2d.Drawable` + `h3d.prim.Primitive`（8 float 的 RawFormat 顶点：x, y, u, v, r, g, b, a）。`CubismHeapsShader`（hxsl，priority=200）在 `Base2d.fragment()`（priority=100）之前执行，通过修改 `pixelColor` 实现遮罩/颜色/透明度。`L2DHeapsObject` 继承 `h2d.Object`，在 `sync(ctx)` 中借助 `hxd.Timer.dt` 自动 update+render。遮罩 RT 使用 `RenderContext.pushTarget`/`popTarget`，配合专用的 `CubismMaskShader`（纯色填充，按遮罩组做 RGB 通道打包）。**混合模式差异**：Heaps 的 `BlendMode.Alpha` 是非预乘（`SrcAlpha, OneMinusSrcAlpha`），而 OpenFL 是预乘（`One, OneMinusSrcAlpha`）—— 所以在 Heaps 中透明度只缩放 alpha（`pixelColor.a *= u_opacity`），OpenFL 中缩放 RGBA（`gl_FragColor *= u_opacity`）。
12. **扩展层（v0.8.0）** —— 可选、可组合的工具类（`L2DMotionQueue`、`L2DLookAt`、`L2DLipSync`、`L2DEventDispatcher`、`L2DModelConstants`）位于 `L2DCore` 之上，只依赖其公开 API。所有扩展都是纯 Haxe、零原生改动，并同时适配三种后端。后端相关关注点（音频振幅、输入事件）被 `IL2DAudioSource` 与 `IL2DInputAdapter` 接口抽象，沿用与 `IL2DRenderer`/`ICubismBridge` 相同的接口优先模式。扩展采用依赖注入（构造函数接收 `L2DCore`）而非继承，从而保留既有包装类 API。
13. **ABI 自检 + 默认安静的日志（v1.2）** —— 48 字节的 drawable 元数据记录只定义一次（C++ 侧 `L2DBatchMeta` + 逐字段 `static_assert`），由 `L2DCore` 的 `META_OFF_*` 常量镜像。`getBatchMetadataLayout()` 每进程上报一次原生布局，Haxe 侧逐字段比对，不一致时抛出差异而不是静默读错位数据。库内所有日志都走 `L2DLog`，由其 `L2DLogLevel` 设定最低输出级别（默认 `Error`，即正式构建只输出真实错误），避免加载模型时把宿主程序的日志刷满。

## 扩展层（v0.8+）

扩展层提供高层工具，减少常见 Live2D 交互模式的样板代码。所有扩展都是**可选**的 —— 用户通过传入 `L2DCore` 引用来构造它们，不改变任何既有 API。

### 设计原则

1. **零原生改动** —— 扩展只使用既有 C API（`startMotion`、`isMotionFinished`、`setDragging`、`setLipSyncValue`、`hitTest`）
2. **依赖注入** —— 扩展在构造函数中接收 `L2DCore`，不继承它
3. **接口优先** —— 后端相关关注点抽象在 `IL2DAudioSource` / `IL2DInputAdapter` 之后
4. **可组合** —— 每个扩展相互独立，用户按需混搭
5. **有状态的 `update(dt)`** —— 扩展自己管理状态，用户在主循环里调用 `update(dt)`

### 扩展一览

| 扩展 | 用途 | 原生依赖 |
|-----------|---------|-------------------|
| `L2DMotionQueue` | 优先级队列 + 空闲恢复 + 完成回调 | `startMotion`、`isMotionFinished`、`startIdleMotion` |
| `L2DLookAt` | 阻尼鼠标 → 头/眼跟随，含死区与自动回正 | `setDragging` |
| `L2DLipSync` | 音频 → 口型同步，含 attack/release 平滑 | `setLipSyncValue`、`setLipSyncEnabled` |
| `L2DEventDispatcher` | 带 token 退订的类型化事件订阅 | `hitTest`（用于 `hitTestAreas`） |
| `L2DModelConstants` | `@:build` 宏：model3.json → 编译期常量 | 无（纯宏） |
| `L2DParts` | 部件透明度链式 DSL + 补间 | `getPartCount`、`getPartId`、`setPartOpacity` |
| `L2DPhysicsTuner` | 运行时重力/风力/强度控制 | `setPhysicsOptions`、`resetPhysics`、`stabilizePhysics` |
| `L2DVTuberModel` | VTube Studio .vtube.json 解析 + 适配 | `loadExpressionFile`、`applyExpressionFile` |
| `L2DDebugOverlay` | 包围盒/参数/命中区可视化（抽象 + 各后端） | `findParameterIndex`、`getParameterValue` |
| `L2DPerfPanel` | 帧时间/批次/mask RT 统计叠层（抽象 + 各后端） | 无（读取 L2DCore 统计） |

### 抽象接口

- **`IL2DAudioSource`** —— `getAmplitude():Float`。默认实现：`L2DCallbackAudioSource`（包装 `() -> Float`）。v1.0 新增 `L2DAudioSourceBase`（组合 `L2DWavFileAudioSource`）+ 三个后端子类：`L2DHeapsAudioSource`（`hxd.snd.Channel.position`）、`L2DOpenFLAudioSource`（`SoundChannel.position`）、`L2DFlixelAudioSource`（`FlxSound.time`）。详见下文 [音频源模式（v1.0）](#音频源模式v10)。
- **`IL2DInputAdapter`** —— `bindMove/bindDown/bindUp(callback)`、`dispose()`。三个实现：`L2DOpenFLInputAdapter`（事件驱动）、`L2DFlixelInputAdapter`（轮询驱动，需要调用 `adapter.update()`）、`L2DHeapsInputAdapter`（事件驱动）。

### 用法示例

```haxe
var dispatcher = new L2DEventDispatcher(core);
var motionQueue = new L2DMotionQueue(core, dispatcher);
motionQueue.enableIdleRecovery("Idle", 3.0);
var lookAt = new L2DLookAt(core);

dispatcher.onMotionFinished((group, no, handle) -> trace('Done: $group#$no'));

// 在 update 循环中：
motionQueue.update(dt);
lookAt.update(dt);

// 输入时：
lookAt.setTarget(mouseX, mouseY);
motionQueue.enqueue("TapBody", 0, 3);  // Force 优先级
dispatcher.hitTestAreas(["Head", "Body"], clickX, clickY);
```

## Heaps 渲染不变量（v1.0）

Heaps 后端在 v1.0 依赖以下三条内部不变量。它们不是公开 API，但记录了代码为何这样组织 —— 后续重构必须保持。

### sync 顺序不变量（D1）

`L2DHeapsObject.sync(ctx)` 必须在 `super.sync(ctx)` **之前**执行 `core.update(dt)` + `core.render()`。

**原因：** h2d 的 `sync` 是自顶向下的 —— 父对象先于子对象。`L2DMeshDrawable`（`L2DHeapsObject` 的子对象）在自己的 `sync` 中读取顶点数来决定是否重新分配 GPU 缓冲。如果 `core.update` 在 `super.sync` 之后执行，drawable 在 sync 时看到的是**上一帧**的顶点数，随后 `core.render` 才产生新顶点，`draw` 不得不再上传一次来追赶。把 `core.update+render` 前置后，drawable 在 sync 时看到的就是当前帧顶点，`draw` 只上传一次。

### Mask RT 缓存池（D3）

`L2DHeapsMaskRTCache` 使用 **POOL** 策略，而不是引用计数的单张 RT。

**为什么不用引用计数：** 两个并发模型共享一张 mask RT 会互相破坏数据。h2d 的 sync 是整棵场景树自顶向下：模型 A 的 sync 把自己的遮罩写进 RT，接着模型 B 的 sync 用 B 的遮罩覆盖同一张 RT，然后模型 A 的 draw 采样 RT —— 读到的是 B 的遮罩。POOL 为每个并发模型分配独立 RT；模型销毁时其 RT 按 `"WxH"` 归还池中供后续模型复用，既避免串味又避免每模型反复分配。

### GPU 缓冲复用（D2）

`L2DMeshDrawable` 持有一个只增不减的 `h3d.Buffer`（`BufferFlag.Dynamic` + `BufferFlag.RawFormat`）。

**原因：** 典型 130 drawable 的模型否则每帧要分配约 130 个 GPU 缓冲。该缓冲跨帧复用，只在容量不足时重新分配。`uploadVector` 原地上传；`render` 显式传入 `drawTri` 数量，把绘制范围限制在活动索引区间，于是"缓冲已分配容量"与"当前活动顶点数"解耦。

### 遮罩组缓冲隔离（D4）

`HeapsRenderer` 在构造函数里预分配 **3 个独立的 `maskDrawables`**（对应 R/G/B 三个遮罩通道）。每个通道拥有自己的只增 `L2DMeshDrawable`，各带独立 `MeshPrimitive` 与 GPU 顶点缓冲。回退路径（`drawSolidTriangles`）使用一个**轮转池**（`fallbackPool`）—— 帧内每次 `drawSolidTriangles` 从池里取一个独立 drawable，保证任意两次 GPU 操作不共用同一缓冲。

**原因：** 早期设计让所有遮罩组共享一个 `maskDrawable`，在组之间调用 `invalidateBuffer()`（销毁+重分配）来规避 GPU 数据竞争。它能工作但很浪费 —— 每次组切换都销毁并重新分配 GPU 缓冲。现设计从构造上消除竞争：每个通道有自己的缓冲，因此对 R 通道缓冲的 `glBufferSubData` 不可能与 G 通道缓冲上尚未完成的 `glDrawElements` 竞争。缓冲按需增长并跨帧复用 —— 没有逐帧分配，也没有销毁/重分配循环。

**遮罩 SSAA：** 物理 mask RT 比逻辑遮罩尺寸大 `MASK_SSAA_FACTOR`（2×），顶点位置按同倍数放大。这样在模型原始分辨率下用双线性过滤采样 RT 时，就能得到超采样的平滑遮罩边缘。

## 音频源模式（v1.0）

`L2DAudioSourceBase` 通过组合 `L2DWavFileAudioSource`（纯 Haxe WAV 解码 + 滑窗 RMS）来实现 `IL2DAudioSource`。各后端子类（`L2DHeapsAudioSource`、`L2DOpenFLAudioSource`、`L2DFlixelAudioSource`）只在自己的构造函数里设置 `wav.positionProvider` —— 一个返回后端实时播放位置（秒）的 `() -> Float` 闭包。这让 RMS 窗口跟踪真实音频播放进度，而不是自走的播放头（后者会漂移）。

**两步更新规则：** `L2DLipSync.update(dt)` 只调用 `source.getAmplitude()` —— 它从不调用 `source.update(dt)`。调用方必须在每帧 `lipSync.update(dt)` **之前**运行 `source.update(dt)`（后者通过 `positionProvider` 推进 RMS 窗口）：

```haxe
source.update(dt);    // 把 RMS 窗口推进到与实时播放位置一致
lipSync.update(dt);   // 读取振幅 → 通过 setLipSyncValue 写入口型参数
```

这种分离让 `L2DLipSync` 与后端无关（它只需要 `getAmplitude()`），同时让后端子类自行掌控播放生命周期（`play`/`stop`/`pause`/`resume`/`volume`）。
