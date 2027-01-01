/**
 * Live2D C API - Flat Interface Implementation
 * 
 * Copyright(c) Live2D Inc. All rights reserved.
 */

#include "live2d_capi.h"
#include "LAppModel_CalcOnly.hpp"
#include "LAppPal_CalcOnly.hpp"
#include "LAppAllocator_Common.hpp"
#include <CubismFramework.hpp>
#include <Id/CubismIdManager.hpp>
#include <Model/CubismModel.hpp>
#include <Motion/CubismMotionQueueManager.hpp>
#include <Effect/CubismPose.hpp>
#include <Live2DCubismCore.hpp>
#include <Model/CubismMoc.hpp>
#include <fstream>
#include <vector>
#include <unordered_map>
#include <LAppDefine.hpp>  // For LAppDefine::CubismLoggingLevel
#include <cstring>
#include <cstddef>
#include <cstdio>
#include <windows.h>

using namespace Live2D::Cubism::Framework;

// ===== Batch Metadata ABI =====
// Single source of truth for the byte layout of one drawable metadata record.
// The Haxe side (live2d.cubism.L2DCore META_OFF_* constants) mirrors this; the
// static_asserts below pin the layout, and l2d_get_batch_metadata_layout lets
// the Haxe side verify its own copy at model load time.
struct L2DBatchMeta
{
    int32_t visible;
    int32_t renderOrder;
    float   opacity;
    int32_t textureIndex;
    int32_t blendMode;
    float   mulR;
    float   mulG;
    float   mulB;
    float   scrR;
    float   scrG;
    float   scrB;
    int32_t vertexDidChange;
};

static_assert(sizeof(L2DBatchMeta) == L2D_BATCH_METADATA_STRIDE,
              "L2DBatchMeta size changed - bump L2D_BATCH_METADATA_ABI and mirror META_OFF_* in L2DCore.hx");
static_assert(offsetof(L2DBatchMeta, visible) == 0,  "L2DBatchMeta.visible offset changed");
static_assert(offsetof(L2DBatchMeta, renderOrder) == 4,  "L2DBatchMeta.renderOrder offset changed");
static_assert(offsetof(L2DBatchMeta, opacity) == 8,  "L2DBatchMeta.opacity offset changed");
static_assert(offsetof(L2DBatchMeta, textureIndex) == 12, "L2DBatchMeta.textureIndex offset changed");
static_assert(offsetof(L2DBatchMeta, blendMode) == 16, "L2DBatchMeta.blendMode offset changed");
static_assert(offsetof(L2DBatchMeta, mulR) == 20, "L2DBatchMeta.mulR offset changed");
static_assert(offsetof(L2DBatchMeta, mulG) == 24, "L2DBatchMeta.mulG offset changed");
static_assert(offsetof(L2DBatchMeta, mulB) == 28, "L2DBatchMeta.mulB offset changed");
static_assert(offsetof(L2DBatchMeta, scrR) == 32, "L2DBatchMeta.scrR offset changed");
static_assert(offsetof(L2DBatchMeta, scrG) == 36, "L2DBatchMeta.scrG offset changed");
static_assert(offsetof(L2DBatchMeta, scrB) == 40, "L2DBatchMeta.scrB offset changed");
static_assert(offsetof(L2DBatchMeta, vertexDidChange) == 44, "L2DBatchMeta.vertexDidChange offset changed");
static_assert(L2D_BATCH_METADATA_FIELD_COUNT == 12, "field count must match L2DBatchMeta members");

// Global allocator
static LAppAllocator_Common s_allocator;

// Convert L2D_Model to LAppModel_CalcOnly
static LAppModel_CalcOnly* GetModel(L2D_Model m)
{
    return reinterpret_cast<LAppModel_CalcOnly*>(m);
}

// Per-model motion UserData event queue. Populated by
// LAppModel_CalcOnly::MotionEventFired (via EnqueueMotionEvent) and
// drained by l2d_poll_motion_events from the Haxe side.
// Declared early so l2d_release_model can erase entries on model teardown.
static std::unordered_map<L2D_Model, std::vector<Csm::csmString>> g_motionEventQueues;

// Called by LAppModel_CalcOnly::MotionEventFired to enqueue a motion
// UserData event for later polling by the Haxe layer.
void EnqueueMotionEvent(L2D_Model m, const Csm::csmString& eventValue)
{
    g_motionEventQueues[m].push_back(eventValue);
}

// ===== Lifecycle =====

L2D_API L2D_Model l2d_load_model(const char* dir, const char* fileName)
{
    OutputDebugStringA("[L2D-CPP] l2d_load_model BEGIN\r\n");
    char buf[512];
    sprintf_s(buf, "[L2D-CPP] dir=%s, fileName=%s\r\n", dir, fileName);
    OutputDebugStringA(buf);

    OutputDebugStringA("[L2D-CPP] Creating LAppModel_CalcOnly...\r\n");
    LAppModel_CalcOnly* model = new LAppModel_CalcOnly();

    OutputDebugStringA("[L2D-CPP] Calling LoadAssets...\r\n");
    model->LoadAssets(dir, fileName);

    if (model->GetModel() == NULL)
    {
        OutputDebugStringA("[L2D-CPP] LoadAssets failed, model is NULL. Deleting and returning NULL.\r\n");
        delete model;
        return NULL;
    }

    OutputDebugStringA("[L2D-CPP] LoadAssets completed\r\n");
    return reinterpret_cast<L2D_Model>(model);
}

L2D_API void l2d_release_model(L2D_Model m)
{
    if (m == NULL) return;
    g_motionEventQueues.erase(m);
    LAppModel_CalcOnly* model = GetModel(m);
    delete model;
}

// ===== Framework Initialization/Cleanup =====

// Global option for CubismFramework
static CubismFramework::Option s_option;

L2D_API void l2d_framework_start_up()
{
    OutputDebugStringA("[L2D-CPP] l2d_framework_start_up BEGIN\r\n");

    OutputDebugStringA("[L2D-CPP] Setting up option...\r\n");
    s_option.LogFunction = LAppPal_CalcOnly::PrintMessage;
    s_option.LoggingLevel = LAppDefine::CubismLoggingLevel;
    s_option.LoadFileFunction = LAppPal_CalcOnly::LoadFileAsBytes;
    s_option.ReleaseBytesFunction = LAppPal_CalcOnly::ReleaseBytes;

    OutputDebugStringA("[L2D-CPP] Calling CubismFramework::StartUp...\r\n");
    csmBool result = CubismFramework::StartUp(&s_allocator, &s_option);
    char buf[256];
    sprintf_s(buf, "[L2D-CPP] StartUp returned: %d\r\n", (int)result);
    OutputDebugStringA(buf);

    OutputDebugStringA("[L2D-CPP] Calling CubismFramework::Initialize...\r\n");
    CubismFramework::Initialize();

    OutputDebugStringA("[L2D-CPP] l2d_framework_start_up END\r\n");
}

L2D_API void l2d_framework_clean_up()
{
    CubismFramework::Dispose();
    CubismFramework::CleanUp();
}

// ===== Update =====

L2D_API void l2d_update(L2D_Model m)
{
    if (m == NULL) return;
    GetModel(m)->Update();
}

L2D_API void l2d_set_delta_time(float dt)
{
    LAppPal_CalcOnly::SetDeltaTime(dt);
}

// ===== Parameters =====

L2D_API int l2d_get_parameter_count(L2D_Model m)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetParameterCount();
}

L2D_API int l2d_find_parameter_index(L2D_Model m, const char* name)
{
    if (m == NULL || name == NULL) return -1;
    CubismModel* model = GetModel(m)->GetModel();
    CubismIdHandle id = CubismFramework::GetIdManager()->GetId(name);
    return model->GetParameterIndex(id);
}

L2D_API float l2d_get_parameter_value(L2D_Model m, int index)
{
    if (m == NULL) return 0.0f;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetParameterValue(index);
}

L2D_API void l2d_set_parameter_value(L2D_Model m, int index, float value, float weight)
{
    if (m == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    model->SetParameterValue(index, value, weight);
    // Persist the change through the next LoadParameters() call in Update().
    // Without this, externally-set parameter values (e.g. VTuber expression
    // toggles from Haxe) are overwritten by the saved state from the previous
    // frame when LoadParameters() runs at the start of the next Update().
    model->SaveParameters();
}

// ===== Animation =====

// CubismMotionQueueEntryHandle is `void*` (64-bit on x64): each entry stores
// `this` pointer as its handle. The Haxe side passes handles as 32-bit Int,
// so a direct cast truncates the high 32 bits and IsFinished() can never
// match the entry — it always returns true ("finished"). We therefore map
// 64-bit native handles to 32-bit IDs at this boundary.
static std::unordered_map<int32_t, CubismMotionQueueEntryHandle> g_motionHandleMap;
static int32_t g_nextMotionHandleId = 1;

L2D_API intptr_t l2d_start_motion(L2D_Model m, const char* group, int no, int priority)
{
    if (m == NULL || group == NULL) return -1;
    CubismMotionQueueEntryHandle handle = GetModel(m)->StartMotion(group, no, priority);
    if (handle == InvalidMotionQueueEntryHandleValue) return -1;
    int32_t id = g_nextMotionHandleId++;
    g_motionHandleMap[id] = handle;
    return static_cast<intptr_t>(id);
}

L2D_API intptr_t l2d_start_random_motion(L2D_Model m, const char* group, int priority)
{
    if (m == NULL || group == NULL) return -1;
    CubismMotionQueueEntryHandle handle = GetModel(m)->StartRandomMotion(group, priority);
    if (handle == InvalidMotionQueueEntryHandleValue) return -1;
    int32_t id = g_nextMotionHandleId++;
    g_motionHandleMap[id] = handle;
    return static_cast<intptr_t>(id);
}

L2D_API intptr_t l2d_start_motion_file(L2D_Model m, const char* path, int priority)
{
    if (m == NULL || path == NULL) return -1;
    CubismMotionQueueEntryHandle handle = GetModel(m)->StartMotionFile(path, priority);
    if (handle == InvalidMotionQueueEntryHandleValue) return -1;
    int32_t id = g_nextMotionHandleId++;
    g_motionHandleMap[id] = handle;
    return static_cast<intptr_t>(id);
}

L2D_API bool l2d_is_motion_finished(L2D_Model m, intptr_t motionHandle)
{
    if (m == NULL) return true;
    int32_t id = static_cast<int32_t>(motionHandle);
    if (id <= 0) return true;
    auto it = g_motionHandleMap.find(id);
    if (it == g_motionHandleMap.end()) return true;
    CubismMotionQueueEntryHandle handle = it->second;
    bool finished = GetModel(m)->IsMotionFinished(handle);
    if (finished)
    {
        g_motionHandleMap.erase(it);
    }
    return finished;
}

L2D_API void l2d_stop_all_motions(L2D_Model m)
{
    if (m == NULL) return;
    // Clears the native motion queue immediately without fadeout.
    // This is necessary when force-switching to an idle animation,
    // because the SDK's StartMotion sets fadeout (not immediate removal)
    // on existing motions, which causes old parameter values to leak
    // into SaveParameters() during the fadeout frame.
    GetModel(m)->StopAllNativeMotions();
}

// ===== Expression =====

L2D_API void l2d_set_expression(L2D_Model m, const char* expressionID)
{
    if (m == NULL || expressionID == NULL) return;
    GetModel(m)->SetExpression(expressionID);
}

L2D_API void l2d_set_random_expression(L2D_Model m)
{
    if (m == NULL) return;
    GetModel(m)->SetRandomExpression();
}

// ===== Interaction =====

L2D_API bool l2d_hit_test(L2D_Model m, const char* areaName, float x, float y)
{
    if (m == NULL || areaName == NULL) return false;
    return GetModel(m)->HitTest(areaName, x, y);
}

L2D_API void l2d_set_dragging(L2D_Model m, float x, float y)
{
    if (m == NULL) return;
    GetModel(m)->SetDragging(x, y);
}

// ===== Drawable Data =====

L2D_API int l2d_get_drawable_count(L2D_Model m)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableCount();
}

L2D_API int l2d_get_drawable_vertex_count(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableVertexCount(drawableIndex);
}

L2D_API void l2d_get_drawable_vertex_positions(L2D_Model m, int drawableIndex, float* outBuf)
{
    if (m == NULL || outBuf == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    const csmFloat32* vertices = model->GetDrawableVertices(drawableIndex);
    int count = model->GetDrawableVertexCount(drawableIndex) * 2;
    memcpy(outBuf, vertices, count * sizeof(float));
}

L2D_API void l2d_get_drawable_vertex_uvs(L2D_Model m, int drawableIndex, float* outBuf)
{
    if (m == NULL || outBuf == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    const Live2D::Cubism::Core::csmVector2* uvs = model->GetDrawableVertexUvs(drawableIndex);
    int count = model->GetDrawableVertexCount(drawableIndex);
    for (int i = 0; i < count; i++)
    {
        outBuf[i * 2] = uvs[i].X;
        outBuf[i * 2 + 1] = uvs[i].Y;
    }
}

L2D_API int l2d_get_drawable_index_count(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableVertexIndexCount(drawableIndex);
}

L2D_API void l2d_get_drawable_indices(L2D_Model m, int drawableIndex, uint16_t* outBuf)
{
    if (m == NULL || outBuf == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    const csmUint16* indices = model->GetDrawableVertexIndices(drawableIndex);
    int count = model->GetDrawableVertexIndexCount(drawableIndex);
    memcpy(outBuf, indices, count * sizeof(uint16_t));
}

L2D_API float l2d_get_drawable_opacity(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return 0.0f;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableOpacity(drawableIndex);
}

L2D_API int l2d_get_drawable_render_order(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    const csmInt32* renderOrders = model->GetRenderOrders();
    return renderOrders[drawableIndex];
}

L2D_API int l2d_get_drawable_texture_index(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return -1;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableTextureIndex(drawableIndex);
}

L2D_API bool l2d_is_drawable_visible(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return false;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableDynamicFlagIsVisible(drawableIndex);
}

L2D_API void l2d_get_drawable_multiply_color(L2D_Model m, int drawableIndex, float* outRGBA)
{
    if (m == NULL || outRGBA == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    auto color = model->GetDrawableMultiplyColor(drawableIndex);
    outRGBA[0] = color.X;
    outRGBA[1] = color.Y;
    outRGBA[2] = color.Z;
    outRGBA[3] = color.W;
}

L2D_API void l2d_get_drawable_screen_color(L2D_Model m, int drawableIndex, float* outRGBA)
{
    if (m == NULL || outRGBA == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    auto color = model->GetDrawableScreenColor(drawableIndex);
    outRGBA[0] = color.X;
    outRGBA[1] = color.Y;
    outRGBA[2] = color.Z;
    outRGBA[3] = color.W;
}

L2D_API int l2d_get_drawable_blend_mode(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableBlendModeType(drawableIndex).GetColorBlendType();
}

// ===== Mask =====

L2D_API int l2d_get_drawable_mask_count(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    const csmInt32* maskCounts = model->GetDrawableMaskCounts();
    return maskCounts[drawableIndex];
}

L2D_API void l2d_get_drawable_masks(L2D_Model m, int drawableIndex, int* outBuf)
{
    if (m == NULL || outBuf == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    const csmInt32** masks = model->GetDrawableMasks();
    const csmInt32* maskCounts = model->GetDrawableMaskCounts();
    int count = maskCounts[drawableIndex];
    memcpy(outBuf, masks[drawableIndex], count * sizeof(int));
}

L2D_API bool l2d_get_drawable_inverted_mask(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return false;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableInvertedMask(drawableIndex);
}

L2D_API bool l2d_get_drawable_dynamic_flag_vertex_positions_did_change(L2D_Model m, int drawableIndex)
{
    if (m == NULL) return false;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetDrawableDynamicFlagVertexPositionsDidChange(drawableIndex);
}

// ===== Batch Metadata =====

L2D_API void l2d_get_drawable_batch_metadata(L2D_Model m, int count, char* outBuf)
{
    if (m == NULL || outBuf == NULL || count <= 0) return;
    CubismModel* model = GetModel(m)->GetModel();
    if (model == NULL) return;

    const csmInt32* renderOrders = model->GetRenderOrders();

    // Fill a struct per drawable so the field order is defined in exactly one
    // place (L2DBatchMeta) instead of being repeated as literal byte offsets.
    for (int i = 0; i < count; i++)
    {
        L2DBatchMeta meta;
        meta.visible = model->GetDrawableDynamicFlagIsVisible(i) ? 1 : 0;
        meta.renderOrder = renderOrders[i];
        meta.opacity = model->GetDrawableOpacity(i);
        meta.textureIndex = model->GetDrawableTextureIndex(i);
        meta.blendMode = model->GetDrawableBlendModeType(i).GetColorBlendType();

        auto mulColor = model->GetDrawableMultiplyColor(i);
        meta.mulR = mulColor.X;
        meta.mulG = mulColor.Y;
        meta.mulB = mulColor.Z;

        auto scrColor = model->GetDrawableScreenColor(i);
        meta.scrR = scrColor.X;
        meta.scrG = scrColor.Y;
        meta.scrB = scrColor.Z;

        meta.vertexDidChange = model->GetDrawableDynamicFlagVertexPositionsDidChange(i) ? 1 : 0;

        memcpy(outBuf + (size_t)i * sizeof(L2DBatchMeta), &meta, sizeof(L2DBatchMeta));
    }
}

L2D_API int l2d_get_batch_metadata_layout(int* outBuf, int bufLen)
{
    if (outBuf == NULL || bufLen < 15) return 0;

    int i = 0;
    outBuf[i++] = L2D_BATCH_METADATA_ABI;
    outBuf[i++] = (int)sizeof(L2DBatchMeta);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, visible);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, renderOrder);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, opacity);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, textureIndex);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, blendMode);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, mulR);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, mulG);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, mulB);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, scrR);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, scrG);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, scrB);
    outBuf[i++] = (int)offsetof(L2DBatchMeta, vertexDidChange);
    outBuf[i++] = L2D_BATCH_METADATA_FIELD_COUNT;
    return i;
}

// ===== Texture Path =====

L2D_API int l2d_get_texture_count(L2D_Model m)
{
    if (m == NULL) return 0;
    return GetModel(m)->GetTextureCount();
}

L2D_API void l2d_get_texture_path(L2D_Model m, int textureIndex, char* outBuf, int bufLen)
{
    if (m == NULL || outBuf == NULL) 
    {
        if (outBuf != NULL && bufLen > 0) outBuf[0] = '\0';
        return;
    }
    GetModel(m)->GetTexturePath(textureIndex, outBuf, bufLen);
}

// ===== Model Info =====

L2D_API float l2d_get_canvas_width(L2D_Model m)
{
    if (m == NULL) return 0.0f;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetCanvasWidthPixel();
}

L2D_API float l2d_get_canvas_height(L2D_Model m)
{
    if (m == NULL) return 0.0f;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetCanvasHeightPixel();
}

// ===== Framework Behavior Control =====

L2D_API void l2d_set_breath_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetBreathEnabled(enabled);
}

L2D_API void l2d_set_eye_blink_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetEyeBlinkEnabled(enabled);
}

L2D_API void l2d_set_expression_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetExpressionEnabled(enabled);
}

L2D_API void l2d_set_look_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetLookEnabled(enabled);
}

L2D_API void l2d_set_physics_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetPhysicsEnabled(enabled);
}

L2D_API void l2d_set_lip_sync_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetLipSyncEnabled(enabled);
}

L2D_API void l2d_set_pose_enabled(L2D_Model m, bool enabled)
{
    if (m == NULL) return;
    GetModel(m)->SetPoseEnabled(enabled);
}

// ===== LipSync Value =====

L2D_API void l2d_set_lip_sync_value(L2D_Model m, float value)
{
    if (m == NULL) return;
    GetModel(m)->SetLipSyncValue(value);
}

// ===== Moc Version Checking =====

L2D_API unsigned int l2d_get_core_version()
{
    return Live2D::Cubism::Core::csmGetVersion();
}

L2D_API unsigned int l2d_get_latest_moc_version()
{
    return Live2D::Cubism::Core::csmGetLatestMocVersion();
}

L2D_API bool l2d_has_moc_consistency(const char* mocFilePath)
{
    if (mocFilePath == NULL)
    {
        OutputDebugStringA("[L2D-CPP] l2d_has_moc_consistency: NULL path\r\n");
        return false;
    }

    // Read moc3 file directly and check consistency (no model loading needed)
    std::ifstream file(mocFilePath, std::ios::binary | std::ios::ate);
    if (!file.is_open())
    {
        char buf[512];
        sprintf_s(buf, "[L2D-CPP] l2d_has_moc_consistency: failed to open file: %s\r\n", mocFilePath);
        OutputDebugStringA(buf);
        return false;
    }

    auto size = file.tellg();
    if (size <= 0)
    {
        char buf[512];
        sprintf_s(buf, "[L2D-CPP] l2d_has_moc_consistency: file is empty: %s\r\n", mocFilePath);
        OutputDebugStringA(buf);
        return false;
    }

    file.seekg(0, std::ios::beg);

    std::vector<char> buffer(size);
    if (!file.read(buffer.data(), size))
    {
        char buf[512];
        sprintf_s(buf, "[L2D-CPP] l2d_has_moc_consistency: failed to read file: %s\r\n", mocFilePath);
        OutputDebugStringA(buf);
        return false;
    }
    file.close();

    bool result = CubismMoc::HasMocConsistencyFromUnrevivedMoc(
        reinterpret_cast<csmByte*>(buffer.data()),
        static_cast<csmSizeInt>(size)
    );

    char buf[512];
    sprintf_s(buf, "[L2D-CPP] l2d_has_moc_consistency: %s -> %s (size=%lld)\r\n",
        mocFilePath, result ? "PASS" : "FAIL", (long long)size);
    OutputDebugStringA(buf);

    return result;
}

// ===== Motion Event Polling =====

L2D_API int l2d_poll_motion_events(L2D_Model m, char* outBuf, int bufLen)
{
    if (m == NULL || outBuf == NULL || bufLen <= 0) return 0;
    auto it = g_motionEventQueues.find(m);
    if (it == g_motionEventQueues.end() || it->second.empty()) return 0;

    int eventCount = 0;
    int writePos = 0;
    for (auto& evt : it->second)
    {
        int evtLen = evt.GetLength() + 1; // include null terminator
        if (writePos + evtLen > bufLen - 1) break; // reserve final null
        memcpy(outBuf + writePos, evt.GetRawString(), evtLen);
        writePos += evtLen;
        eventCount++;
    }
    outBuf[writePos] = '\0'; // double-null terminator
    it->second.clear(); // auto-clear after poll
    return eventCount;
}

L2D_API void l2d_clear_motion_events(L2D_Model m)
{
    if (m == NULL) return;
    auto it = g_motionEventQueues.find(m);
    if (it != g_motionEventQueues.end()) it->second.clear();
}

// ===== Parts API =====

L2D_API int l2d_get_part_count(L2D_Model m)
{
    if (m == NULL) return 0;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetPartCount();
}

L2D_API int l2d_find_part_index(L2D_Model m, const char* name)
{
    if (m == NULL || name == NULL) return -1;
    CubismModel* model = GetModel(m)->GetModel();
    CubismIdHandle id = CubismFramework::GetIdManager()->GetId(name);
    return model->GetPartIndex(id);
}

L2D_API void l2d_get_part_id(L2D_Model m, int partIndex, char* outBuf, int bufLen)
{
    if (m == NULL || outBuf == NULL || bufLen <= 0)
    {
        if (outBuf != NULL && bufLen > 0) outBuf[0] = '\0';
        return;
    }
    CubismModel* model = GetModel(m)->GetModel();
    CubismIdHandle id = model->GetPartId(partIndex);
    if (id == NULL)
    {
        outBuf[0] = '\0';
        return;
    }
    const char* name = id->GetString().GetRawString();
    strncpy_s(outBuf, bufLen, name, _TRUNCATE);
}

L2D_API float l2d_get_part_opacity(L2D_Model m, int partIndex)
{
    if (m == NULL) return 0.0f;
    CubismModel* model = GetModel(m)->GetModel();
    return model->GetPartOpacity(partIndex);
}

L2D_API void l2d_set_part_opacity(L2D_Model m, int partIndex, float opacity)
{
    if (m == NULL) return;
    CubismModel* model = GetModel(m)->GetModel();
    model->SetPartOpacity(partIndex, opacity);
}

// ===== Pose Reset =====

L2D_API void l2d_reset_pose(L2D_Model m)
{
    if (m == NULL) return;
    LAppModel_CalcOnly* model = GetModel(m);
    Csm::CubismPose* pose = model->GetPose();
    if (pose != NULL)
    {
        pose->Reset(model->GetModel());
    }
}

// ===== Physics Runtime Tuning =====

L2D_API void l2d_set_physics_options(L2D_Model m, float gravityX, float gravityY, float windX, float windY)
{
    if (m == NULL) return;
    GetModel(m)->SetPhysicsOptions(gravityX, gravityY, windX, windY);
}

L2D_API void l2d_get_physics_options(L2D_Model m, float* outGravityX, float* outGravityY, float* outWindX, float* outWindY)
{
    if (m == NULL)
    {
        if (outGravityX) *outGravityX = 0.0f;
        if (outGravityY) *outGravityY = -1.0f;
        if (outWindX) *outWindX = 0.0f;
        if (outWindY) *outWindY = 0.0f;
        return;
    }
    GetModel(m)->GetPhysicsOptions(outGravityX, outGravityY, outWindX, outWindY);
}

L2D_API void l2d_reset_physics(L2D_Model m)
{
    if (m == NULL) return;
    GetModel(m)->ResetPhysics();
}

L2D_API void l2d_stabilize_physics(L2D_Model m)
{
    if (m == NULL) return;
    GetModel(m)->StabilizePhysics();
}
