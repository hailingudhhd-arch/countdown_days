#include "renderer_selection.h"

#include <dxgi.h>
#include <windows.h>

namespace {

CountdownRendererSelection selected_renderer{false, false};

bool OnlyLegacyIntelGpu() {
  IDXGIFactory1* factory = nullptr;
  if (FAILED(CreateDXGIFactory1(__uuidof(IDXGIFactory1),
                               reinterpret_cast<void**>(&factory)))) {
    return false;
  }
  bool legacy = false;
  bool modern_hardware = false;
  for (UINT index = 0;; ++index) {
    IDXGIAdapter1* adapter = nullptr;
    if (factory->EnumAdapters1(index, &adapter) == DXGI_ERROR_NOT_FOUND) break;
    if (adapter == nullptr) break;
    DXGI_ADAPTER_DESC1 description{};
    if (SUCCEEDED(adapter->GetDesc1(&description)) &&
        !(description.Flags & DXGI_ADAPTER_FLAG_SOFTWARE)) {
      // DXGI only enumerates here; no additional graphics device or GPU heap.
      // This exact Ivy Bridge family was measured on this host: Impeller/GLES
      // ~84ms p95 versus sampled Skia ~10ms, with the same complete optics.
      const bool ivy_bridge = description.VendorId == 0x8086 &&
          (description.DeviceId == 0x0162 || description.DeviceId == 0x0166 ||
           description.DeviceId == 0x016A || description.DeviceId == 0x016B);
      legacy = legacy || ivy_bridge;
      const bool physical_gpu = description.VendorId == 0x8086 ||
          description.VendorId == 0x10DE || description.VendorId == 0x1002;
      modern_hardware = modern_hardware || (physical_gpu && !ivy_bridge);
    }
    adapter->Release();
  }
  factory->Release();
  return legacy && !modern_hardware;
}

}  // namespace

CountdownRendererSelection SelectCountdownRenderer(bool requested_impeller,
                                                  bool force_skia,
                                                  bool force_impeller) {
  const bool legacy = requested_impeller && !force_impeller && OnlyLegacyIntelGpu();
  // Preserve the stored user preference. Choose the measured compatible
  // backend on this old driver, keeping refraction, dispersion and lighting.
  selected_renderer = {
      !force_skia && (force_impeller || (requested_impeller && !legacy)), legacy};
  return selected_renderer;
}

CountdownRendererSelection GetCountdownRendererSelection() {
  return selected_renderer;
}
