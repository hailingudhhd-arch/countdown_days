#include <algorithm>
#include <cctype>
#include <cstdio>
#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <string>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"
#include "renderer_selection.h"

namespace {

std::wstring ReadEnvironmentVariable(const wchar_t* name) {
  const DWORD required = ::GetEnvironmentVariableW(name, nullptr, 0);
  if (required == 0) {
    return {};
  }

  std::wstring value(required, L'\0');
  const DWORD written =
      ::GetEnvironmentVariableW(name, value.data(), required);
  if (written == 0 || written >= required) {
    return {};
  }
  value.resize(written);
  return value;
}

// The compatibility renderer is the low-memory default. Impeller remains a
// user-owned opt-in for the heaviest ShaderFilter path and takes effect after
// a full restart.
bool IsImpellerExplicitlyEnabled() {
  std::wstring application_data = ReadEnvironmentVariable(L"LOCALAPPDATA");
  if (application_data.empty()) {
    application_data = ReadEnvironmentVariable(L"APPDATA");
  }
  if (application_data.empty()) {
    return false;
  }
  const std::wstring settings_path =
      application_data + L"\\countdown_days\\glass-settings.v1.json";

  HANDLE file = ::CreateFileW(
      settings_path.c_str(), GENERIC_READ,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
      OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return false;
  }

  LARGE_INTEGER size{};
  if (!::GetFileSizeEx(file, &size) || size.QuadPart <= 0 ||
      size.QuadPart > 1024 * 1024) {
    ::CloseHandle(file);
    return false;
  }

  std::string contents(static_cast<size_t>(size.QuadPart), '\0');
  DWORD bytes_read = 0;
  const bool read_ok =
      ::ReadFile(file, contents.data(), static_cast<DWORD>(contents.size()),
                 &bytes_read, nullptr) != FALSE;
  ::CloseHandle(file);
  if (!read_ok) {
    return false;
  }
  contents.resize(bytes_read);
  contents.erase(
      std::remove_if(contents.begin(), contents.end(),
                     [](unsigned char value) { return std::isspace(value); }),
      contents.end());
  return contents.find("\"highPerformanceGpuEnabled\":true") !=
         std::string::npos;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Unicode escapes keep this runner source portable across Windows code pages.
  constexpr wchar_t kWindowTitle[] = L"\u5012\u6570\u65e5";
  HANDLE single_instance_mutex = ::CreateMutexW(
      nullptr, TRUE, L"Local\\io.github.hailingudhhd.countdown_days.single_instance");
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing_window = ::FindWindowW(nullptr, kWindowTitle);
    if (existing_window != nullptr) {
      ::ShowWindow(existing_window, SW_RESTORE);
      ::SetForegroundWindow(existing_window);
    }
    ::CloseHandle(single_instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // Avoid reserving Impeller's large Windows GPU heaps unless the user has
  // explicitly selected the high-performance renderer. The setting remains
  // reversible and the runtime still performs a real ShaderFilter capability
  // check after restart.
  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  // Explicit diagnostic invocation only: validate the compatibility renderer
  // without modifying the user's persisted GPU setting. Normal launches keep
  // following the original preference. Both modes use the same Flutter UI.
  const bool verify_skia = std::find(command_line_arguments.begin(),
      command_line_arguments.end(), "--glass-verify-skia") !=
      command_line_arguments.end();
  const bool verify_impeller = std::find(command_line_arguments.begin(),
      command_line_arguments.end(), "--glass-verify-impeller") !=
      command_line_arguments.end();
  const bool requested_impeller = IsImpellerExplicitlyEnabled();
  const auto selection = SelectCountdownRenderer(
      requested_impeller, verify_skia, verify_impeller);
  std::fprintf(stderr,
      "[LiquidGlass] requestedImpeller=%d actualImpeller=%d legacyIntelCompatibility=%d\n",
      requested_impeller, selection.use_impeller, selection.legacy_intel_compatibility);
  project.set_impeller_switch(selection.use_impeller
      ? flutter::ImpellerSwitch::Enabled : flutter::ImpellerSwitch::Disabled);

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kWindowTitle, origin, size)) {
    if (single_instance_mutex != nullptr) {
      ::ReleaseMutex(single_instance_mutex);
      ::CloseHandle(single_instance_mutex);
    }
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    // The Flutter view is a focused child HWND, so catch F11 at the thread
    // message-pump level rather than relying on a parent-window key message.
    if (msg.message == WM_KEYDOWN && msg.wParam == VK_F11) {
      window.ToggleFullscreen();
      continue;
    }
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (single_instance_mutex != nullptr) {
    ::ReleaseMutex(single_instance_mutex);
    ::CloseHandle(single_instance_mutex);
  }
  return EXIT_SUCCESS;
}
