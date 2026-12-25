#include "win32_window.h"

#include <cwchar>
#include <dwmapi.h>
#include <flutter_windows.h>
#include <windowsx.h>

#include "resource.h"

namespace {

// Numeric attributes keep the runner buildable with an older Windows SDK while
// still feature-probing the installed DWM at runtime. DwmSetWindowAttribute
// returns E_INVALIDARG when the operating system does not implement a value.
constexpr DWORD kDwmwaWindowCornerPreference = 33;
constexpr DWORD kDwmwaBorderColor = 34;
constexpr DWORD kDwmwaSystemBackdropType = 38;
constexpr DWORD kDwmwaRedirectionBitmapAlpha = 39;
constexpr int kDwmCornerRound = 2;
constexpr int kDwmBackdropDesktopAcrylic = 3;
constexpr COLORREF kDwmColorNone = 0xFFFFFFFE;

// Keep the real Win32 caption and system buttons. DWM still supplies the
// Acrylic backdrop behind the client area, while Windows 11 owns the title-bar
// metrics, hover states, snap layout, and accessibility behavior.
constexpr DWORD kWindowStyle =
    WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN | WS_CLIPSIBLINGS;

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

LRESULT HitTestResizeBorder(HWND hwnd, LPARAM lparam) {
  RECT bounds{};
  if (!GetWindowRect(hwnd, &bounds)) {
    return HTNOWHERE;
  }

  const LONG_PTR style = GetWindowLongPtr(hwnd, GWL_STYLE);
  if ((style & WS_THICKFRAME) == 0 || IsZoomed(hwnd)) {
    return HTCLIENT;
  }

  const UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
  const int frame_x = GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi) +
                      GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
  const int frame_y = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
                      GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
  const POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  const bool left =
      point.x >= bounds.left && point.x < bounds.left + frame_x;
  const bool right =
      point.x < bounds.right && point.x >= bounds.right - frame_x;
  const bool top = point.y >= bounds.top && point.y < bounds.top + frame_y;
  const bool bottom =
      point.y < bounds.bottom && point.y >= bounds.bottom - frame_y;

  if (top && left) {
    return HTTOPLEFT;
  }
  if (top && right) {
    return HTTOPRIGHT;
  }
  if (bottom && left) {
    return HTBOTTOMLEFT;
  }
  if (bottom && right) {
    return HTBOTTOMRIGHT;
  }
  if (left) {
    return HTLEFT;
  }
  if (right) {
    return HTRIGHT;
  }
  if (top) {
    return HTTOP;
  }
  if (bottom) {
    return HTBOTTOM;
  }
  return HTCLIENT;
}

void LogDwmDiagnostics(const Win32Window::DwmDiagnostics& diagnostics) {
  wchar_t message[384]{};
  swprintf_s(
      message,
      L"[countdown_days:DWM] composition=%d composition_hr=0x%08lX "
      L"corner_hr=0x%08lX border_hr=0x%08lX backdrop_hr=0x%08lX "
      L"read_hr=0x%08lX requested=%d observed=%d frame_hr=0x%08lX "
      L"redirection_alpha_hr=0x%08lX active=%d\n",
      diagnostics.composition_enabled ? 1 : 0,
      static_cast<unsigned long>(diagnostics.composition_result),
      static_cast<unsigned long>(diagnostics.corner_result),
      static_cast<unsigned long>(diagnostics.border_result),
      static_cast<unsigned long>(diagnostics.backdrop_result),
      static_cast<unsigned long>(diagnostics.backdrop_read_result),
      diagnostics.requested_backdrop, diagnostics.observed_backdrop,
      static_cast<unsigned long>(diagnostics.frame_result),
      static_cast<unsigned long>(diagnostics.redirection_alpha_result),
      diagnostics.IsNativeBackdropActive() ? 1 : 0);
  OutputDebugStringW(message);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  HWND window = CreateWindow(
      window_class, title.c_str(), kWindowStyle,
      Scale(origin.x, scale_factor), Scale(origin.y, scale_factor),
      Scale(size.width, scale_factor), Scale(size.height, scale_factor),
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  RefreshDwmAttributes();

  return OnCreate();
}

bool Win32Window::Show() {
  return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_NCHITTEST:
      // With the normal Win32 caption present, DefWindowProc supplies the
      // Windows 11 caption buttons, snap hit zones, and native resize cursor.
      // Only the temporary F11 borderless state needs our custom resize math.
      if ((GetWindowLongPtr(hwnd, GWL_STYLE) & WS_CAPTION) != 0) {
        return DefWindowProc(hwnd, message, wparam, lparam);
      }
      return HitTestResizeBorder(hwnd, lparam);

    case WM_ERASEBKGND:
      // The parent must not paint an opaque brush over the DWM backdrop.
      return 1;

    case WM_DESTROY:
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOMPOSITIONCHANGED:
    case WM_DWMCOLORIZATIONCOLORCHANGED:
    case WM_THEMECHANGED:
    case WM_SETTINGCHANGE:
      RefreshDwmAttributes();
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

const Win32Window::DwmDiagnostics& Win32Window::GetDwmDiagnostics() const {
  return dwm_diagnostics_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::RefreshDwmAttributes() {
  if (window_handle_ == nullptr) {
    return;
  }

  BOOL composition_enabled = FALSE;
  dwm_diagnostics_.composition_result =
      DwmIsCompositionEnabled(&composition_enabled);
  dwm_diagnostics_.composition_enabled =
      SUCCEEDED(dwm_diagnostics_.composition_result) && composition_enabled;
  dwm_diagnostics_.corner_result = E_FAIL;
  dwm_diagnostics_.border_result = E_FAIL;
  dwm_diagnostics_.backdrop_result = E_FAIL;
  dwm_diagnostics_.backdrop_read_result = E_FAIL;
  dwm_diagnostics_.frame_result = E_FAIL;
  dwm_diagnostics_.redirection_alpha_result = E_FAIL;
  dwm_diagnostics_.requested_backdrop = kDwmBackdropDesktopAcrylic;
  dwm_diagnostics_.observed_backdrop = 0;

  if (!dwm_diagnostics_.composition_enabled) {
    LogDwmDiagnostics(dwm_diagnostics_);
    return;
  }

  const int corner = kDwmCornerRound;
  dwm_diagnostics_.corner_result = DwmSetWindowAttribute(
      window_handle_, kDwmwaWindowCornerPreference, &corner, sizeof(corner));
  dwm_diagnostics_.border_result =
      DwmSetWindowAttribute(window_handle_, kDwmwaBorderColor, &kDwmColorNone,
                            sizeof(kDwmColorNone));

  const int backdrop = kDwmBackdropDesktopAcrylic;
  dwm_diagnostics_.backdrop_result = DwmSetWindowAttribute(
      window_handle_, kDwmwaSystemBackdropType, &backdrop, sizeof(backdrop));
  // Attribute 39 is available on newer Windows builds and declares that the
  // top-level GDI redirection bitmap contains premultiplied alpha. It can help
  // current DWM builds, but it is not a prerequisite for SYSTEMBACKDROP_TYPE:
  // older supported builds may return E_INVALIDARG while Acrylic still works.
  // Flutter's own child surface is composed separately.
  const BOOL use_premultiplied_alpha = TRUE;
  dwm_diagnostics_.redirection_alpha_result = DwmSetWindowAttribute(
      window_handle_, kDwmwaRedirectionBitmapAlpha,
      &use_premultiplied_alpha, sizeof(use_premultiplied_alpha));
  dwm_diagnostics_.backdrop_read_result = DwmGetWindowAttribute(
      window_handle_, kDwmwaSystemBackdropType,
      &dwm_diagnostics_.observed_backdrop,
      sizeof(dwm_diagnostics_.observed_backdrop));

  const MARGINS margins{-1, -1, -1, -1};
  dwm_diagnostics_.frame_result =
      DwmExtendFrameIntoClientArea(window_handle_, &margins);
  LogDwmDiagnostics(dwm_diagnostics_);
}
