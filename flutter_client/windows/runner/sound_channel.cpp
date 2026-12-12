#include "sound_channel.h"

#include <windows.h>
#include <mmsystem.h>

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <vector>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

// Buffers live until the app exits, so async playback never reads freed memory.
std::map<std::string, std::vector<uint8_t>> g_sounds;
std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;

template <typename T>
const T* Arg(const EncodableMap& args, const char* key) {
  auto it = args.find(EncodableValue(key));
  return it == args.end() ? nullptr : std::get_if<T>(&it->second);
}

void Handle(const flutter::MethodCall<EncodableValue>& call,
            std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const std::string* name = args ? Arg<std::string>(*args, "name") : nullptr;
  if (call.method_name() == "load") {
    const auto* data = args ? Arg<std::vector<uint8_t>>(*args, "data") : nullptr;
    if (!name || !data) {
      result->Error("bad_args", "load(name, data)");
      return;
    }
    if (g_sounds.count(*name)) PlaySoundW(nullptr, nullptr, 0);
    g_sounds[*name] = *data;
    result->Success();
  } else if (call.method_name() == "play") {
    auto it = name ? g_sounds.find(*name) : g_sounds.end();
    if (it != g_sounds.end()) {
      PlaySoundW(reinterpret_cast<LPCWSTR>(it->second.data()), nullptr,
                 SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
    }
    result->Success();
  } else {
    result->NotImplemented();
  }
}

}  // namespace

void RegisterSoundChannel(flutter::BinaryMessenger* messenger) {
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "davinci/sound", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(Handle);
}
