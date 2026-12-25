#include "flutter_window.h"

#include <cstdint>
#include <optional>
#include <psapi.h>
#include <shellapi.h>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"
#include "renderer_selection.h"

namespace {

constexpr UINT kTrayCallbackMessage = WM_APP + 0x17;
constexpr UINT kTrayIconId = 1;
constexpr UINT kTrayOpenCommand = 0x5101;
constexpr UINT kTrayExitCommand = 0x5102;

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  background_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "countdown_days/window",
          &flutter::StandardMethodCodec::GetInstance());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  background_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<
                 flutter::MethodResult<flutter::EncodableValue>> result) {
        const std::string& method = call.method_name();
        if (method == "dwmDiagnostics") {
          const DwmDiagnostics& state = GetDwmDiagnostics();
          flutter::EncodableMap values;
          values[flutter::EncodableValue("backdropHresult")] =
              flutter::EncodableValue(
                  static_cast<int64_t>(state.backdrop_result));
          values[flutter::EncodableValue("backdropReadHresult")] =
              flutter::EncodableValue(
                  static_cast<int64_t>(state.backdrop_read_result));
          values[flutter::EncodableValue("frameHresult")] =
              flutter::EncodableValue(static_cast<int64_t>(state.frame_result));
          values[flutter::EncodableValue("redirectionAlphaHresult")] =
              flutter::EncodableValue(
                  static_cast<int64_t>(state.redirection_alpha_result));
          values[flutter::EncodableValue("nativeBackdropActive")] =
              flutter::EncodableValue(state.IsNativeBackdropActive());
          const auto renderer = GetCountdownRendererSelection();
          values[flutter::EncodableValue("impellerActive")] =
              flutter::EncodableValue(renderer.use_impeller);
          values[flutter::EncodableValue("legacyIntelCompatibility")] =
              flutter::EncodableValue(renderer.legacy_intel_compatibility);
          result->Success(flutter::EncodableValue(values));
          return;
        }
        result->NotImplemented();
      });
  AddTrayIcon();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  background_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                               WPARAM const wparam,
                               LPARAM const lparam) noexcept {
  if ((message == WM_DWMCOLORIZATIONCOLORCHANGED ||
       message == WM_THEMECHANGED || message == WM_SETTINGCHANGE) &&
      background_channel_) {
    background_channel_->InvokeMethod("renderStateChanged", nullptr);
  }

  if (message == kTrayCallbackMessage) {
    // With NOTIFYICON_VERSION_4, Windows puts the notification event in the
    // LOWORD and the icon ID in the HIWORD. Older shells send the event as the
    // entire lParam. Keep an alternate packed form too, because a few third
    // party taskbar hosts still emit the pre-v4 order. Reading this backwards
    // makes a Windows 11 right-click look like icon ID 1 and silently drops
    // the menu request.
    UINT tray_event = static_cast<UINT>(lparam);
    const UINT low_word = LOWORD(lparam);
    const UINT high_word = HIWORD(lparam);
    if (high_word == kTrayIconId && low_word != 0) {
      tray_event = low_word;
    } else if (low_word == kTrayIconId && high_word != 0) {
      tray_event = high_word;
    }
    switch (tray_event) {
      case WM_RBUTTONUP:
      case WM_CONTEXTMENU:
        ShowTrayMenu();
        return 0;
      case WM_LBUTTONUP:
      case NIN_SELECT:
      case NIN_KEYSELECT:
        RestoreFromTray();
        return 0;
    }
  }

  // Let the system deliver tray-menu selections as normal window commands.
  // This is more reliable than pulling a command ID from TrackPopupMenu on
  // some Windows 11 taskbar hosts, where the return value can be zero even
  // though the user selected an item.
  if (message == WM_COMMAND) {
    switch (LOWORD(wparam)) {
      case kTrayOpenCommand:
        RestoreFromTray();
        return 0;
      case kTrayExitCommand:
        ExitFromTray();
        return 0;
    }
  }

  // Closing the title-bar button keeps the Flutter engine, countdown timers,
  // and persisted settings alive. The user explicitly exits from the tray.
  if (message == WM_CLOSE && !is_exiting_ && tray_icon_added_) {
    HideToTray();
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::AddTrayIcon() {
  HWND const hwnd = GetHandle();
  if (hwnd == nullptr || tray_icon_added_) {
    return;
  }

  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = hwnd;
  data.uID = kTrayIconId;
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayCallbackMessage;
  data.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(data.szTip, L"\u5012\u6570\u65e5 - \u6b63\u5728\u540e\u53f0\u8fd0\u884c");
  tray_icon_added_ = Shell_NotifyIconW(NIM_ADD, &data) == TRUE;
  if (tray_icon_added_) {
    data.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &data);
  }
}

void FlutterWindow::RemoveTrayIcon() {
  HWND const hwnd = GetHandle();
  if (hwnd == nullptr || !tray_icon_added_) {
    return;
  }
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = hwnd;
  data.uID = kTrayIconId;
  Shell_NotifyIconW(NIM_DELETE, &data);
  tray_icon_added_ = false;
}

void FlutterWindow::HideToTray() {
  HWND const hwnd = GetHandle();
  if (hwnd != nullptr) {
    if (background_channel_) {
      background_channel_->InvokeMethod("hidden", nullptr);
    }
    ShowWindow(hwnd, SW_HIDE);
    ShowBackgroundNotice();
    // The logical Dart heap stays alive for countdowns, while Windows is free
    // to shed cold working-set pages after the Flutter cache has been cleared.
    EmptyWorkingSet(GetCurrentProcess());
  }
}

void FlutterWindow::ShowBackgroundNotice() {
  if (!tray_icon_added_ || tray_notice_shown_) {
    return;
  }
  HWND const hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = hwnd;
  data.uID = kTrayIconId;
  data.uFlags = NIF_INFO;
  data.dwInfoFlags = NIIF_INFO;
  wcscpy_s(data.szInfoTitle, L"\u5012\u6570\u65e5\u6b63\u5728\u540e\u53f0\u8fd0\u884c");
  wcscpy_s(
      data.szInfo,
      L"\u8bf7\u5728\u4efb\u52a1\u680f\u53f3\u4e0b\u89d2\u67e5\u627e\u56fe\u6807\uff1b"
      L"\u5982\u679c\u6ca1\u770b\u5230\uff0c\u8bf7\u70b9\u51fb ^ \u5c55\u5f00\u9690\u85cf\u56fe\u6807\u3002"
      L"\u53f3\u952e\u56fe\u6807\u53ef\u4ee5\u9000\u51fa\u3002");
  Shell_NotifyIconW(NIM_MODIFY, &data);
  tray_notice_shown_ = true;
}

void FlutterWindow::RestoreFromTray() {
  HWND const hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(hwnd);
}

void FlutterWindow::ShowTrayMenu() {
  HWND const hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  HMENU const menu = CreatePopupMenu();
  if (menu == nullptr) {
    return;
  }
  AppendMenuW(menu, MF_STRING, kTrayOpenCommand, L"\u6253\u5f00\u5012\u6570\u65e5");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kTrayExitCommand, L"\u9000\u51fa");

  POINT point{};
  GetCursorPos(&point);
  SetForegroundWindow(hwnd);
  // Return the command explicitly instead of relying on the notification area
  // host to forward WM_COMMAND. On some Windows 11 taskbar builds a hidden
  // owner receives neither the automatic command nor a reliable return value
  // unless TPM_RETURNCMD and TPM_NONOTIFY are requested together.
  const UINT command = TrackPopupMenuEx(
      menu, TPM_RIGHTBUTTON | TPM_RETURNCMD | TPM_NONOTIFY, point.x, point.y,
      hwnd, nullptr);
  DestroyMenu(menu);
  if (command != 0) {
    PostMessage(hwnd, WM_COMMAND, MAKEWPARAM(command, 0), 0);
  }
  PostMessage(hwnd, WM_NULL, 0, 0);
}

void FlutterWindow::ExitFromTray() {
  if (is_exiting_) {
    return;
  }
  is_exiting_ = true;
  RemoveTrayIcon();
  // This is an explicit user command, not the title-bar hide-to-tray path.
  // The Flutter child can occasionally retain a window message during teardown
  // on Windows 11, leaving an invisible process behind. All app mutations are
  // persisted when made, so terminate the process directly after the tray icon
  // is removed instead of depending on the framework shutdown sequence.
  ExitProcess(0);
}

void FlutterWindow::ToggleFullscreen() {
  HWND const hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }

  if (!is_fullscreen_) {
    windowed_style_ = GetWindowLongPtr(hwnd, GWL_STYLE);
    windowed_placement_.length = sizeof(WINDOWPLACEMENT);
    GetWindowPlacement(hwnd, &windowed_placement_);

    HMONITOR const monitor =
        MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO monitor_info{sizeof(MONITORINFO)};
    if (!GetMonitorInfo(monitor, &monitor_info)) {
      return;
    }

    SetWindowLongPtr(hwnd, GWL_STYLE,
                     windowed_style_ & ~static_cast<LONG_PTR>(WS_OVERLAPPEDWINDOW));
    const RECT& bounds = monitor_info.rcMonitor;
    SetWindowPos(hwnd, HWND_TOP, bounds.left, bounds.top,
                 bounds.right - bounds.left, bounds.bottom - bounds.top,
                 SWP_FRAMECHANGED | SWP_NOOWNERZORDER);
    is_fullscreen_ = true;
    RefreshDwmAttributes();
    return;
  }

  SetWindowLongPtr(hwnd, GWL_STYLE, windowed_style_);
  SetWindowPlacement(hwnd, &windowed_placement_);
  SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
               SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                   SWP_NOOWNERZORDER);
  is_fullscreen_ = false;
  RefreshDwmAttributes();
}
