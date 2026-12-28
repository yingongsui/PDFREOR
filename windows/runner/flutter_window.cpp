#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <windows.h>

#include <cstdint>
#include <cstring>
#include <cwchar>
#include <optional>
#include <utility>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

constexpr size_t kMaxClipboardImageBytes = 24 * 1024 * 1024;

std::wstring Utf16FromUtf8(const std::string& utf8_string) {
  if (utf8_string.empty()) {
    return std::wstring();
  }
  const int target_length = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, utf8_string.data(),
      static_cast<int>(utf8_string.length()), nullptr, 0);
  if (target_length <= 0) {
    return std::wstring();
  }
  std::wstring utf16_string(static_cast<size_t>(target_length), L'\0');
  const int converted_length = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, utf8_string.data(),
      static_cast<int>(utf8_string.length()), utf16_string.data(),
      target_length);
  if (converted_length <= 0) {
    return std::wstring();
  }
  return utf16_string;
}

bool HasPdfExtension(const std::wstring& path) {
  if (path.size() < 4) {
    return false;
  }
  return ::_wcsicmp(path.c_str() + (path.size() - 4), L".pdf") == 0;
}

bool IsExistingFile(const std::wstring& wide_path) {
  if (wide_path.empty()) {
    return false;
  }
  const DWORD attrs = ::GetFileAttributesW(wide_path.c_str());
  return attrs != INVALID_FILE_ATTRIBUTES &&
         (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

std::vector<uint8_t> ReadClipboardImageBytes(HWND owner) {
  if (!::OpenClipboard(owner)) {
    return {};
  }

  std::vector<uint8_t> output;
  const UINT png_format = ::RegisterClipboardFormatW(L"PNG");
  if (png_format != 0 && ::IsClipboardFormatAvailable(png_format)) {
    const HANDLE hdata = ::GetClipboardData(png_format);
    if (hdata != nullptr) {
      const size_t data_size = static_cast<size_t>(::GlobalSize(hdata));
      const auto* bytes = static_cast<const uint8_t*>(::GlobalLock(hdata));
      if (bytes != nullptr) {
        if (data_size >= 8 && data_size <= kMaxClipboardImageBytes &&
            bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E &&
            bytes[3] == 0x47) {
          output.assign(bytes, bytes + data_size);
        }
        ::GlobalUnlock(hdata);
      }
    }
  }

  if (output.empty() && ::IsClipboardFormatAvailable(CF_DIB)) {
    const HANDLE hdib = ::GetClipboardData(CF_DIB);
    if (hdib != nullptr) {
      const size_t dib_size = static_cast<size_t>(::GlobalSize(hdib));
      const auto* dib_bytes = static_cast<const uint8_t*>(::GlobalLock(hdib));
      if (dib_bytes != nullptr) {
        if (dib_size >= sizeof(BITMAPINFOHEADER) &&
            dib_size <= kMaxClipboardImageBytes) {
          BITMAPINFOHEADER bih{};
          std::memcpy(&bih, dib_bytes, sizeof(BITMAPINFOHEADER));

          DWORD palette_bytes = 0;
          if (bih.biClrUsed > 0) {
            palette_bytes = bih.biClrUsed * static_cast<DWORD>(sizeof(RGBQUAD));
          } else if (bih.biBitCount > 0 && bih.biBitCount <= 8) {
            palette_bytes = (1u << bih.biBitCount) *
                            static_cast<DWORD>(sizeof(RGBQUAD));
          } else if (bih.biCompression == BI_BITFIELDS) {
            palette_bytes = 12;
          }

          const DWORD header_and_palette = bih.biSize + palette_bytes;
          const size_t total_size = sizeof(BITMAPFILEHEADER) + dib_size;
          if (header_and_palette <= dib_size) {
            BITMAPFILEHEADER bfh{};
            bfh.bfType = 0x4D42;  // 'BM'
            bfh.bfSize = static_cast<DWORD>(total_size);
            bfh.bfOffBits =
                static_cast<DWORD>(sizeof(BITMAPFILEHEADER)) + header_and_palette;

            output.resize(total_size);
            std::memcpy(output.data(), &bfh, sizeof(BITMAPFILEHEADER));
            std::memcpy(output.data() + sizeof(BITMAPFILEHEADER), dib_bytes,
                        dib_size);
          }
        }
        ::GlobalUnlock(hdib);
      }
    }
  }

  ::CloseClipboard();
  return output;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             std::string initial_pdf_path)
    : project_(project), pending_initial_pdf_path_(std::move(initial_pdf_path)) {
  if (!pending_initial_pdf_path_.empty()) {
    const std::wstring wide_path = Utf16FromUtf8(pending_initial_pdf_path_);
    if (!IsExistingFile(wide_path) || !HasPdfExtension(wide_path)) {
      pending_initial_pdf_path_.clear();
    }
  }
}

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
  SetupPlatformChannels();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  ::DragAcceptFiles(GetHandle(), TRUE);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetupPlatformChannels() {
  auto* messenger = flutter_controller_->engine()->messenger();
  const auto* codec = &flutter::StandardMethodCodec::GetInstance();

  intent_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "com.yin.pdfreor/intent", codec);
  intent_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "consumeInitialPdfPath") {
          if (pending_initial_pdf_path_.empty()) {
            result->Success(flutter::EncodableValue());
          } else {
            std::string path = std::move(pending_initial_pdf_path_);
            pending_initial_pdf_path_.clear();
            result->Success(flutter::EncodableValue(path));
          }
        } else {
          result->NotImplemented();
        }
      });

  desktop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "com.yin.pdfreor/desktop", codec);
  desktop_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto& method = call.method_name();
        if (method == "openUrl") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto it = args->find(flutter::EncodableValue("url"));
          if (it == args->end()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto* raw_url = std::get_if<std::string>(&it->second);
          if (raw_url == nullptr || raw_url->empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const std::wstring wide_url = Utf16FromUtf8(*raw_url);
          if (wide_url.rfind(L"http://", 0) != 0 &&
              wide_url.rfind(L"https://", 0) != 0) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const INT_PTR exec_res = reinterpret_cast<INT_PTR>(::ShellExecuteW(
              nullptr, L"open", wide_url.c_str(), nullptr, nullptr,
              SW_SHOWNORMAL));
          result->Success(flutter::EncodableValue(exec_res > 32));
          return;
        }

        if (method == "openFile") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto it = args->find(flutter::EncodableValue("path"));
          if (it == args->end()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto* raw_path = std::get_if<std::string>(&it->second);
          if (raw_path == nullptr || raw_path->empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const std::wstring wide_path = Utf16FromUtf8(*raw_path);
          if (!IsExistingFile(wide_path)) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const INT_PTR exec_res = reinterpret_cast<INT_PTR>(
              ::ShellExecuteW(nullptr, L"open", wide_path.c_str(), nullptr,
                              nullptr, SW_SHOWNORMAL));
          result->Success(flutter::EncodableValue(exec_res > 32));
          return;
        }

        if (method == "revealInFolder") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto it = args->find(flutter::EncodableValue("path"));
          if (it == args->end()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto* raw_path = std::get_if<std::string>(&it->second);
          if (raw_path == nullptr || raw_path->empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const std::wstring wide_path = Utf16FromUtf8(*raw_path);
          if (wide_path.empty() ||
              ::GetFileAttributesW(wide_path.c_str()) ==
                  INVALID_FILE_ATTRIBUTES) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          wchar_t full_buf[MAX_PATH];
          const DWORD full_len =
              ::GetFullPathNameW(wide_path.c_str(), MAX_PATH, full_buf, nullptr);
          const std::wstring target =
              (full_len > 0 && full_len < MAX_PATH) ? std::wstring(full_buf)
                                                    : wide_path;
          const std::wstring select_arg = L"/select,\"" + target + L"\"";
          const INT_PTR exec_res = reinterpret_cast<INT_PTR>(
              ::ShellExecuteW(nullptr, L"open", L"explorer.exe",
                              select_arg.c_str(), nullptr, SW_SHOWNORMAL));
          result->Success(flutter::EncodableValue(exec_res > 32));
          return;
        }

        if (method == "getClipboardImage") {
          std::vector<uint8_t> bytes = ReadClipboardImageBytes(GetHandle());
          if (bytes.empty()) {
            result->Success(flutter::EncodableValue());
          } else {
            result->Success(flutter::EncodableValue(std::move(bytes)));
          }
          return;
        }

        result->NotImplemented();
      });
}

void FlutterWindow::OnDestroy() {
  intent_channel_ = nullptr;
  desktop_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
      flutter_controller_->engine()->ReloadSystemFonts();
      break;

    case WM_DROPFILES: {
      HDROP hdrop = reinterpret_cast<HDROP>(wparam);
      const UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
      for (UINT i = 0; i < count; ++i) {
        const UINT len = ::DragQueryFileW(hdrop, i, nullptr, 0);
        if (len == 0) {
          continue;
        }
        std::wstring wide_path(static_cast<size_t>(len) + 1, L'\0');
        const UINT copied =
            ::DragQueryFileW(hdrop, i, wide_path.data(), len + 1);
        if (copied == 0) {
          continue;
        }
        wide_path.resize(static_cast<size_t>(copied));
        if (!IsExistingFile(wide_path) || !HasPdfExtension(wide_path)) {
          continue;
        }
        const std::string utf8_path = Utf8FromUtf16(wide_path.c_str());
        if (utf8_path.empty()) {
          continue;
        }
        if (intent_channel_) {
          intent_channel_->InvokeMethod(
              "onOpenExternalPdf",
              std::make_unique<flutter::EncodableValue>(utf8_path));
        } else {
          pending_initial_pdf_path_ = utf8_path;
        }
      }
      ::DragFinish(hdrop);
      return 0;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
