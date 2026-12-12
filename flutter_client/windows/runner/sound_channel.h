#ifndef RUNNER_SOUND_CHANNEL_H_
#define RUNNER_SOUND_CHANNEL_H_

#include <flutter/binary_messenger.h>

// "davinci/sound" channel: load(name, data) keeps a WAV in memory,
// play(name) plays it with PlaySound.
void RegisterSoundChannel(flutter::BinaryMessenger* messenger);

#endif  // RUNNER_SOUND_CHANNEL_H_
