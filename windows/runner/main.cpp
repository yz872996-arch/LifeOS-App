#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter_windows.h>
#include <windows.h>

#include <cstdint>
#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

struct RendererSettings {
  bool gpu_acceleration = true;
  std::string gpu_preference = "auto";
};

// Unix epoch milliseconds for the moment this process was created. Flutter
// cannot report it from Dart because engine start-up finishes before main()
// runs, so the native runner stamps it here.
int64_t ProcessStartUnixMs() {
  FILETIME creation{};
  FILETIME exit{};
  FILETIME kernel{};
  FILETIME user{};
  if (!::GetProcessTimes(::GetCurrentProcess(), &creation, &exit, &kernel,
                         &user)) {
    return 0;
  }
  ULARGE_INTEGER ticks{};
  ticks.LowPart = creation.dwLowDateTime;
  ticks.HighPart = creation.dwHighDateTime;
  // FILETIME counts 100ns intervals from 1601-01-01 UTC.
  constexpr uint64_t kEpochDelta100ns = 116444736000000000ULL;
  if (ticks.QuadPart <= kEpochDelta100ns) {
    return 0;
  }
  return static_cast<int64_t>((ticks.QuadPart - kEpochDelta100ns) / 10000ULL);
}

std::string CurrentDisplayAdapter() {
  DISPLAY_DEVICEW device{};
  device.cb = sizeof(device);
  for (DWORD index = 0; ::EnumDisplayDevicesW(nullptr, index, &device, 0);
       ++index) {
    if ((device.StateFlags & DISPLAY_DEVICE_PRIMARY_DEVICE) == 0) {
      device.cb = sizeof(device);
      continue;
    }
    char buffer[256] = {};
    const int written = ::WideCharToMultiByte(
        CP_UTF8, 0, device.DeviceString, -1, buffer, sizeof(buffer) - 1,
        nullptr, nullptr);
    return written > 0 ? std::string(buffer, written - 1) : std::string();
  }
  return {};
}

std::string SanitizeArgumentValue(const std::string& value) {
  std::string clean;
  clean.reserve(value.size());
  for (const char ch : value) {
    if (ch == '\n' || ch == '\r' || ch == '=') {
      clean.push_back(' ');
    } else {
      clean.push_back(ch);
    }
  }
  return clean;
}

std::wstring RendererSettingsPath() {
  wchar_t buffer[MAX_PATH];
  const DWORD length =
      ::GetEnvironmentVariableW(L"LOCALAPPDATA", buffer, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) {
    return L"";
  }
  return std::wstring(buffer, length) + L"\\LifeOS\\renderer.ini";
}

std::string ReadSmallTextFile(const std::wstring& path) {
  if (path.empty()) {
    return {};
  }
  HANDLE handle = ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                                nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                                nullptr);
  if (handle == INVALID_HANDLE_VALUE) {
    return {};
  }
  char buffer[512] = {};
  DWORD bytes_read = 0;
  const BOOL ok = ::ReadFile(handle, buffer, sizeof(buffer) - 1, &bytes_read,
                             nullptr);
  ::CloseHandle(handle);
  return ok ? std::string(buffer, bytes_read) : std::string();
}

RendererSettings ReadRendererSettings() {
  RendererSettings settings;
  const std::string text = ReadSmallTextFile(RendererSettingsPath());
  size_t start = 0;
  while (start < text.size()) {
    size_t end = text.find('\n', start);
    if (end == std::string::npos) {
      end = text.size();
    }
    std::string line = text.substr(start, end - start);
    if (!line.empty() && line.back() == '\r') {
      line.pop_back();
    }
    const size_t separator = line.find('=');
    if (separator != std::string::npos) {
      const std::string key = line.substr(0, separator);
      const std::string value = line.substr(separator + 1);
      if (key == "gpu_acceleration") {
        settings.gpu_acceleration = value != "0";
      } else if (key == "gpu_preference") {
        settings.gpu_preference = value;
      }
    }
    start = end + 1;
  }
  return settings;
}

// The pre-create DPI math can overshoot the work area on some 200% displays,
// pushing the dock and right-side content off screen. Clamp using the real
// window bounds once the window exists.
void FitWindowToWorkArea(HWND window) {
  HMONITOR monitor = ::MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  RECT bounds{};
  if (monitor == nullptr || !::GetMonitorInfo(monitor, &info) ||
      !::GetWindowRect(window, &bounds)) {
    return;
  }
  const int width = bounds.right - bounds.left;
  const int height = bounds.bottom - bounds.top;
  const int max_width = info.rcWork.right - info.rcWork.left;
  const int max_height = info.rcWork.bottom - info.rcWork.top;
  if (width <= max_width && height <= max_height) {
    return;
  }
  const int next_width = (width < max_width - 16) ? width : max_width - 16;
  const int next_height = (height < max_height - 16) ? height : max_height - 16;
  const int next_x = info.rcWork.left + (max_width - next_width) / 2;
  const int next_y = info.rcWork.top + (max_height - next_height) / 2;
  ::SetWindowPos(
      window, nullptr, next_x, next_y, next_width, next_height,
      SWP_NOZORDER | SWP_NOACTIVATE);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  const RendererSettings renderer_settings = ReadRendererSettings();
  project.set_impeller_switch(renderer_settings.gpu_acceleration
                                  ? flutter::ImpellerSwitch::Enabled
                                  : flutter::ImpellerSwitch::Disabled);
  if (!renderer_settings.gpu_acceleration ||
      renderer_settings.gpu_preference == "auto") {
    project.set_gpu_preference(flutter::GpuPreference::NoPreference);
  } else if (renderer_settings.gpu_preference == "power") {
    project.set_gpu_preference(flutter::GpuPreference::LowPowerPreference);
  } else if (renderer_settings.gpu_preference == "high") {
    project.set_gpu_preference(
        flutter::GpuPreference::HighPerformancePreference);
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  // These two extra arguments feed the in-app performance panel with values
  // only the native side can observe: real process start and the adapter that
  // Windows selected for this session.
  const int64_t process_start_ms = ProcessStartUnixMs();
  if (process_start_ms > 0) {
    command_line_arguments.push_back("--lifeos-launch-ms=" +
                                     std::to_string(process_start_ms));
  }
  const std::string adapter = SanitizeArgumentValue(CurrentDisplayAdapter());
  if (!adapter.empty()) {
    command_line_arguments.push_back("--lifeos-adapter=" + adapter);
  }

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  // Logical size; Win32Window::Create scales it for the monitor DPI.
  Win32Window::Size size(1100, 720);
  RECT work_area{};
  if (::SystemParametersInfo(SPI_GETWORKAREA, 0, &work_area, 0)) {
    HMONITOR monitor = ::MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTONEAREST);
    const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    const double scale = (dpi > 0 ? dpi : 96) / 96.0;
    const double work_width_px = work_area.right - work_area.left;
    const double work_height_px = work_area.bottom - work_area.top;
    const int work_width = static_cast<int>(work_width_px / scale);
    const int work_height = static_cast<int>(work_height_px / scale);
    if (work_width > 64 && static_cast<int>(size.width) > work_width - 32) {
      size.width = static_cast<unsigned int>(work_width - 32);
    }
    if (work_height > 64 &&
        static_cast<int>(size.height) > work_height - 32) {
      size.height = static_cast<unsigned int>(work_height - 32);
    }
    const double origin_x_px =
        work_area.left + (work_width_px - size.width * scale) / 2.0;
    const double origin_y_px =
        work_area.top + (work_height_px - size.height * scale) / 2.0;
    origin.x = static_cast<int>(origin_x_px / scale);
    origin.y = static_cast<int>(origin_y_px / scale);
  }
  if (!window.Create(L"LifeOS", origin, size)) {
    return EXIT_FAILURE;
  }
  FitWindowToWorkArea(window.GetHandle());
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
