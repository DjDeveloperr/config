// hypr_workspace_clip.cpp — Clips each workspace's windows to its own sliding
// viewport frame during workspace swipes and slide animations so off-screen
// scrolling-layout tape windows never bleed across workspace boundaries.

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/plugins/HookSystem.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/helpers/math/Math.hpp>
#include <hyprland/src/debug/log/Logger.hpp>

#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

namespace {

HANDLE          g_handle          = nullptr;
CFunctionHook*  g_renderWindowHk  = nullptr;
CFunctionHook*  g_scissorBoxHk    = nullptr;
CHyprSignalListener g_stageListener;

bool            g_clipActive      = false;
CBox            g_clipBox         = {};
PHLMONITORREF   g_clipMonitor;

using RenderWindowFn = void (*)(
    Render::IHyprRenderer* thisptr,
    Render::CRenderContext& ctx,
    PHLWINDOW pWindow,
    PHLMONITOR pMonitor,
    const Render::SWindowRenderPresentation& presentation,
    const Time::steady_tp& time,
    bool decorate,
    Render::eRenderPassMode mode,
    bool ignorePosition,
    bool standalone);

using ScissorBoxFn = void (*)(
    Render::GL::CHyprOpenGLImpl* thisptr,
    Render::CRenderContext& ctx,
    const CBox& box,
    bool transform);

class CWorkspaceClipPassElement : public IPassElement {
  public:
    CWorkspaceClipPassElement(bool enable, const CBox& clipBoxPx, PHLMONITOR monitor)
        : m_enable(enable)
        , m_clipBoxPx(clipBoxPx)
        , m_monitor(monitor)
    {
    }

    ~CWorkspaceClipPassElement() override = default;

    std::vector<UP<IPassElement>> draw(Render::CRenderContext&) override
    {
        if (m_enable) {
            g_clipActive  = true;
            g_clipBox     = m_clipBoxPx;
            g_clipMonitor = m_monitor;
        } else {
            g_clipActive  = false;
            g_clipBox     = {};
            g_clipMonitor.reset();
        }
        return {};
    }

    bool needsLiveBlur(Render::CRenderContext&) override { return false; }
    bool needsPrecomputeBlur(Render::CRenderContext&) override { return false; }
    bool undiscardable(Render::CRenderContext&) override { return true; }
    bool disableSimplification(Render::CRenderContext&) override { return true; }

    const char* passName() override { return "CWorkspaceClipPassElement"; }
    ePassElementType type() override { return EK_CUSTOM; }

  private:
    bool          m_enable = false;
    CBox          m_clipBoxPx;
    PHLMONITORREF m_monitor;
};

void hkScissorBox(Render::GL::CHyprOpenGLImpl* thisptr, Render::CRenderContext& ctx, const CBox& box, bool transform)
{
    auto orig = reinterpret_cast<ScissorBoxFn>(g_scissorBoxHk->m_original);
    if (!orig)
        return;

    if (g_clipActive && !ctx.m_renderingSnapshot) {
        auto curMon  = ctx.m_data.pMonitor.lock();
        auto clipMon = g_clipMonitor.lock();
        if (curMon && clipMon && curMon == clipMon &&
            ctx.m_data.projectionType == Render::RPT_MONITOR &&
            ctx.m_data.currentFB == ctx.m_data.mainFB) {

            CBox clip = g_clipBox;
            if (!transform && curMon->m_transform != WL_OUTPUT_TRANSFORM_NORMAL) {
                clip.transform(
                    Math::wlTransformToHyprutils(Math::invertTransform(curMon->m_transform)),
                    curMon->m_pixelSize.x,
                    curMon->m_pixelSize.y);
            }

            const double ix0 = std::max(box.x, clip.x);
            const double iy0 = std::max(box.y, clip.y);
            const double ix1 = std::min(box.x + box.w, clip.x + clip.w);
            const double iy1 = std::min(box.y + box.h, clip.y + clip.h);

            CBox clipped{
                ix0,
                iy0,
                std::max(0.0, ix1 - ix0),
                std::max(0.0, iy1 - iy0),
            };
            orig(thisptr, ctx, clipped, transform);
            return;
        }
    }

    orig(thisptr, ctx, box, transform);
}

void hkRenderWindow(
    Render::IHyprRenderer* thisptr,
    Render::CRenderContext& ctx,
    PHLWINDOW pWindow,
    PHLMONITOR pMonitor,
    const Render::SWindowRenderPresentation& presentation,
    const Time::steady_tp& time,
    bool decorate,
    Render::eRenderPassMode mode,
    bool ignorePosition,
    bool standalone)
{
    auto orig = reinterpret_cast<RenderWindowFn>(g_renderWindowHk->m_original);
    if (!orig)
        return;

    if (!pWindow || !pMonitor || ignorePosition || standalone ||
        ctx.m_renderingSnapshot ||
        static_cast<bool>(pWindow->m_state & Desktop::View::WINDOW_STATE_PINNED)) {
        orig(thisptr, ctx, pWindow, pMonitor, presentation, time, decorate, mode, ignorePosition, standalone);
        return;
    }

    auto ws = pWindow->m_workspace;
    if (!ws || ws->type() == Workspace::eWorkspaceType::SPECIAL) {
        orig(thisptr, ctx, pWindow, pMonitor, presentation, time, decorate, mode, ignorePosition, standalone);
        return;
    }

    const Vector2D wsOff = ws->m_renderOffset->value();
    if (std::abs(wsOff.x) <= 0.5 && std::abs(wsOff.y) <= 0.5) {
        // Stationary workspace: zero overhead.
        orig(thisptr, ctx, pWindow, pMonitor, presentation, time, decorate, mode, ignorePosition, standalone);
        return;
    }

    // Check whether this window was completely outside the workspace's monitor
    // viewport prior to the workspace swipe/slide (e.g. off-screen scrolling tape).
    CBox localWinBox = pWindow->getFullWindowBoundingBox();
    localWinBox.translate(-pMonitor->m_position);

    constexpr double kShadowMargin = 32.0;
    const double monW = pMonitor->m_size.x;
    const double monH = pMonitor->m_size.y;

    const bool completelyOffscreen =
        (localWinBox.x + localWinBox.w <= -kShadowMargin) ||
        (localWinBox.x >= monW + kShadowMargin) ||
        (localWinBox.y + localWinBox.h <= -kShadowMargin) ||
        (localWinBox.y >= monH + kShadowMargin);

    if (completelyOffscreen) {
        return;
    }

    // Compute the workspace's sliding viewport bounds in scaled framebuffer pixels.
    const double scale = static_cast<double>(pMonitor->m_scale);
    const double pxW   = pMonitor->m_pixelSize.x;
    const double pxH   = pMonitor->m_pixelSize.y;

    double x0 = std::clamp(std::floor(wsOff.x * scale), 0.0, pxW);
    double y0 = std::clamp(std::floor(wsOff.y * scale), 0.0, pxH);
    double x1 = std::clamp(std::ceil((wsOff.x + monW) * scale), 0.0, pxW);
    double y1 = std::clamp(std::ceil((wsOff.y + monH) * scale), 0.0, pxH);

    if (x1 <= x0 || y1 <= y0) {
        return;
    }

    CBox clipBoxPx{x0, y0, x1 - x0, y1 - y0};

    Render::IHyprRenderer::addPassElement(ctx, makeUnique<CWorkspaceClipPassElement>(true, clipBoxPx, pMonitor));
    orig(thisptr, ctx, pWindow, pMonitor, presentation, time, decorate, mode, ignorePosition, standalone);
    Render::IHyprRenderer::addPassElement(ctx, makeUnique<CWorkspaceClipPassElement>(false, CBox{}, pMonitor));
}

} // namespace

// Force GCC to emit the inline Hyprland ABI hash symbol in .dynsym for dlsym()
[[gnu::used]] static const char* (*const g_keepClientHashSym)() = &__hyprland_api_get_client_hash;

APICALL EXPORT std::string PLUGIN_API_VERSION()
{
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle)
{
    g_handle = handle;

    if (std::string(__hyprland_api_get_hash()) != std::string(__hyprland_api_get_client_hash())) {
        HyprlandAPI::addNotification(
            g_handle,
            "[hypr-workspace-clip] Hyprland ABI version mismatch!",
            CHyprColor{1.0f, 0.25f, 0.25f, 1.0f},
            5000);
        throw std::runtime_error("[hypr-workspace-clip] Version mismatch");
    }

    // Find Render::IHyprRenderer::renderWindow
    auto rwMatches = HyprlandAPI::findFunctionsByName(g_handle, "renderWindow");
    void* rwAddr = nullptr;
    for (const auto& m : rwMatches) {
        if (m.demangled.find("Render::IHyprRenderer::renderWindow(") != std::string::npos) {
            rwAddr = m.address;
            break;
        }
    }
    if (!rwAddr) {
        throw std::runtime_error("[hypr-workspace-clip] Failed to locate IHyprRenderer::renderWindow");
    }

    // Find Render::GL::CHyprOpenGLImpl::scissor(Render::CRenderContext&, Hyprutils::Math::CBox const&, bool)
    auto scMatches = HyprlandAPI::findFunctionsByName(g_handle, "scissor");
    void* scAddr = nullptr;
    for (const auto& m : scMatches) {
        if (m.demangled.find("CHyprOpenGLImpl::scissor(Render::CRenderContext&, Hyprutils::Math::CBox const&, bool)") != std::string::npos) {
            scAddr = m.address;
            break;
        }
    }
    if (!scAddr) {
        throw std::runtime_error("[hypr-workspace-clip] Failed to locate CHyprOpenGLImpl::scissor(CRenderContext&, CBox const&, bool)");
    }

    g_renderWindowHk = HyprlandAPI::createFunctionHook(g_handle, rwAddr, reinterpret_cast<void*>(&hkRenderWindow));
    g_scissorBoxHk   = HyprlandAPI::createFunctionHook(g_handle, scAddr, reinterpret_cast<void*>(&hkScissorBox));

    if (!g_renderWindowHk || !g_renderWindowHk->hook() ||
        !g_scissorBoxHk   || !g_scissorBoxHk->hook()) {
        if (g_renderWindowHk) g_renderWindowHk->unhook();
        if (g_scissorBoxHk)   g_scissorBoxHk->unhook();
        throw std::runtime_error("[hypr-workspace-clip] Failed to install function hooks");
    }

    g_stageListener = Event::bus()->m_events.render.stage.listen([](Event::SRenderStageEvent ev) {
        if (ev.stage == RENDER_BEGIN || ev.stage == RENDER_POST_WINDOWS ||
            ev.stage == RENDER_LAST_MOMENT || ev.stage == RENDER_POST) {
            g_clipActive = false;
            g_clipMonitor.reset();
        }
    });

    return {"hypr-workspace-clip",
            "Clips scrolling-layout workspaces to their viewport bounds during workspace swipes",
            "dj",
            "0.1.0"};
}

APICALL EXPORT void PLUGIN_EXIT()
{
    g_clipActive = false;
    g_clipMonitor.reset();
    g_stageListener.reset();
    if (g_pHyprRenderer) {
        auto& ctx = g_pHyprRenderer->context();
        ctx.m_pass.removeAllOfType("CWorkspaceClipPassElement");
        auto& curPass = Render::IHyprRenderer::currentPass(ctx);
        if (&curPass != &ctx.m_pass)
            curPass.removeAllOfType("CWorkspaceClipPassElement");
    }
    if (g_scissorBoxHk) {
        g_scissorBoxHk->unhook();
        g_scissorBoxHk = nullptr;
    }
    if (g_renderWindowHk) {
        g_renderWindowHk->unhook();
        g_renderWindowHk = nullptr;
    }
}
