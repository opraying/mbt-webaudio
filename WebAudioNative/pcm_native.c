#if !defined(_WIN32) && !defined(__APPLE__)
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#endif

#include <moonbit.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
typedef volatile LONG mbt_atomic_i32;
typedef volatile LONG64 mbt_atomic_u64;
static inline int32_t mbt_load_i32(mbt_atomic_i32 *p) {
  return (int32_t)InterlockedCompareExchange(p, 0, 0);
}
static inline void mbt_store_i32(mbt_atomic_i32 *p, int32_t v) {
  InterlockedExchange(p, (LONG)v);
}
static inline uint64_t mbt_load_u64(mbt_atomic_u64 *p) {
  return (uint64_t)InterlockedCompareExchange64(p, 0, 0);
}
static inline void mbt_store_u64(mbt_atomic_u64 *p, uint64_t v) {
  InterlockedExchange64(p, (LONG64)v);
}
static inline uint64_t mbt_add_u64(mbt_atomic_u64 *p, uint64_t d) {
  return (uint64_t)InterlockedExchangeAdd64(p, (LONG64)d);
}
#else
#include <pthread.h>
#include <stdatomic.h>
#include <time.h>
typedef _Atomic int32_t mbt_atomic_i32;
typedef _Atomic uint64_t mbt_atomic_u64;
static inline int32_t mbt_load_i32(mbt_atomic_i32 *p) {
  return atomic_load_explicit(p, memory_order_acquire);
}
static inline void mbt_store_i32(mbt_atomic_i32 *p, int32_t v) {
  atomic_store_explicit(p, v, memory_order_release);
}
static inline uint64_t mbt_load_u64(mbt_atomic_u64 *p) {
  return atomic_load_explicit(p, memory_order_acquire);
}
static inline void mbt_store_u64(mbt_atomic_u64 *p, uint64_t v) {
  atomic_store_explicit(p, v, memory_order_release);
}
static inline uint64_t mbt_add_u64(mbt_atomic_u64 *p, uint64_t d) {
  return atomic_fetch_add_explicit(p, d, memory_order_acq_rel);
}
#endif

#if defined(__APPLE__)
#include <TargetConditionals.h>
#if !TARGET_OS_WATCH
#include <AudioToolbox/AudioToolbox.h>
#endif
#elif defined(__linux__)
#include <dlfcn.h>
#endif

/* Backend kind codes mapped to strings in MoonBit */
enum {
  MBT_BACKEND_NULL = 0,
  MBT_BACKEND_COREAUDIO = 1,
  MBT_BACKEND_COREAUDIO_REMOTEIO = 2,
  MBT_BACKEND_COREAUDIO_NULL = 3,
  MBT_BACKEND_PULSEAUDIO = 4,
  MBT_BACKEND_ALSA = 5,
  MBT_BACKEND_LINUX_NULL = 6,
  MBT_BACKEND_WASAPI = 7,
  MBT_BACKEND_WIN32_NULL = 8,
  MBT_BACKEND_AAUDIO = 9,
  MBT_BACKEND_ANDROID_NULL = 10,
  MBT_BACKEND_WATCHOS_NULL = 11
};

#if defined(__linux__) && !defined(__ANDROID__)
typedef struct pa_simple pa_simple;
typedef struct {
  int format;
  uint32_t rate;
  uint8_t channels;
} mbt_pa_sample_spec;
typedef struct {
  uint32_t maxlength;
  uint32_t tlength;
  uint32_t prebuf;
  uint32_t minreq;
  uint32_t fragsize;
} mbt_pa_buffer_attr;
typedef pa_simple *(*fn_pa_simple_new)(
    const char *server, const char *name, int dir, const char *dev,
    const char *stream_name, const mbt_pa_sample_spec *ss, const void *map,
    const mbt_pa_buffer_attr *attr, int *error);
typedef int (*fn_pa_simple_write)(pa_simple *s, const void *data, size_t bytes, int *error);
typedef int (*fn_pa_simple_drain)(pa_simple *s, int *error);
typedef void (*fn_pa_simple_free)(pa_simple *s);

typedef struct _snd_pcm snd_pcm_t;
typedef int (*fn_snd_pcm_open)(snd_pcm_t **pcm, const char *name, int stream, int mode);
typedef int (*fn_snd_pcm_set_params)(
    snd_pcm_t *pcm, int format, int access, unsigned int channels,
    unsigned int rate, int soft_resample, unsigned int latency);
typedef long (*fn_snd_pcm_writei)(snd_pcm_t *pcm, const void *buffer, unsigned long size);
typedef int (*fn_snd_pcm_recover)(snd_pcm_t *pcm, int err, int silent);
typedef int (*fn_snd_pcm_close)(snd_pcm_t *pcm);
#endif

#if defined(__ANDROID__)
typedef struct AAudioStreamStruct AAudioStream;
typedef struct AAudioStreamBuilderStruct AAudioStreamBuilder;
typedef int32_t (*fn_aaudio_data_cb)(
    AAudioStream *stream, void *userData, void *audioData, int32_t numFrames);
typedef int32_t (*fn_AAudio_createStreamBuilder)(AAudioStreamBuilder **builder);
typedef void (*fn_AAudioStreamBuilder_setFormat)(AAudioStreamBuilder *b, int32_t format);
typedef void (*fn_AAudioStreamBuilder_setChannelCount)(AAudioStreamBuilder *b, int32_t count);
typedef void (*fn_AAudioStreamBuilder_setSampleRate)(AAudioStreamBuilder *b, int32_t rate);
typedef void (*fn_AAudioStreamBuilder_setPerformanceMode)(AAudioStreamBuilder *b, int32_t mode);
typedef void (*fn_AAudioStreamBuilder_setDataCallback)(
    AAudioStreamBuilder *b, fn_aaudio_data_cb cb, void *userData);
typedef int32_t (*fn_AAudioStreamBuilder_openStream)(
    AAudioStreamBuilder *b, AAudioStream **stream);
typedef int32_t (*fn_AAudioStreamBuilder_delete)(AAudioStreamBuilder *b);
typedef int32_t (*fn_AAudioStream_requestStart)(AAudioStream *s);
typedef int32_t (*fn_AAudioStream_requestPause)(AAudioStream *s);
typedef int32_t (*fn_AAudioStream_close)(AAudioStream *s);
#endif

typedef struct MbtNativeAudioStream {
  double sample_rate;
  int32_t channels;
  int32_t frames_per_buffer;
  int32_t backend_kind;

  /* Main lock-free SPSC float32 ring buffer (frames) */
  float *ring;
  uint64_t cap_frames;
  mbt_atomic_u64 write_frame;
  mbt_atomic_u64 read_frame;

  /* Hardware-callback monitor tap SPSC ring buffer (frames) */
  float *mon_ring;
  uint64_t mon_cap_frames;
  mbt_atomic_i32 mon_ready;
  mbt_atomic_u64 mon_write_frame;
  mbt_atomic_u64 mon_read_frame;

  /* Telemetry & lifecycle */
  mbt_atomic_i32 running;
  mbt_atomic_i32 stop_requested;
  mbt_atomic_i32 closed;
  mbt_atomic_u64 frames_rendered;
  mbt_atomic_u64 underrun_count;

  /* Worker thread (for pacing / Linux PulseAudio / ALSA / Windows) */
  int32_t has_thread;
#if defined(_WIN32)
  HANDLE thread_handle;
#else
  pthread_t thread_handle;
#endif

#if defined(__APPLE__) && !TARGET_OS_WATCH
  AudioUnit audio_unit;
  int32_t au_initialized;
  int32_t au_started;
#endif

#if defined(__linux__) && !defined(__ANDROID__)
  void *pa_dl;
  pa_simple *pa_stream;
  fn_pa_simple_write pa_write;
  fn_pa_simple_drain pa_drain;
  fn_pa_simple_free pa_free;

  void *alsa_dl;
  snd_pcm_t *alsa_pcm;
  fn_snd_pcm_writei alsa_writei;
  fn_snd_pcm_recover alsa_recover;
  fn_snd_pcm_close alsa_close;
#endif

#if defined(__ANDROID__)
  void *aa_dl;
  AAudioStream *aa_stream;
  fn_AAudioStream_requestStart aa_start;
  fn_AAudioStream_requestPause aa_pause;
  fn_AAudioStream_close aa_close;
#endif
} MbtNativeAudioStream;

/* Record rendered interleaved float32 frames into the optional monitor tap */
static void mbt_monitor_push(MbtNativeAudioStream *s, const float *src, uint32_t frames) {
  if (!mbt_load_i32(&s->mon_ready) || s->mon_ring == NULL || s->mon_cap_frames == 0) {
    return;
  }
  uint64_t w = mbt_load_u64(&s->mon_write_frame);
  uint64_t r = mbt_load_u64(&s->mon_read_frame);
  uint64_t used = (w >= r) ? (w - r) : 0;
  if (used >= s->mon_cap_frames) {
    return;
  }
  uint64_t avail = s->mon_cap_frames - used;
  uint64_t n = ((uint64_t)frames < avail) ? (uint64_t)frames : avail;
  uint32_t ch = (uint32_t)s->channels;
  for (uint64_t i = 0; i < n; i++) {
    uint64_t dst_idx = ((w + i) % s->mon_cap_frames) * ch;
    memcpy(&s->mon_ring[dst_idx], &src[i * ch], (size_t)ch * sizeof(float));
  }
  mbt_store_u64(&s->mon_write_frame, w + n);
}

/* Pull `frames` interleaved float32 frames from SPSC ring buffer into `dst`. */
static void mbt_ring_drain(MbtNativeAudioStream *s, float *dst, uint32_t frames) {
  uint32_t ch = (uint32_t)s->channels;
  if (!mbt_load_i32(&s->running) || mbt_load_i32(&s->closed)) {
    memset(dst, 0, (size_t)frames * ch * sizeof(float));
    return;
  }
  uint64_t w = mbt_load_u64(&s->write_frame);
  uint64_t r = mbt_load_u64(&s->read_frame);
  uint64_t avail = (w >= r) ? (w - r) : 0;
  uint64_t to_read = ((uint64_t)frames < avail) ? (uint64_t)frames : avail;

  for (uint64_t i = 0; i < to_read; i++) {
    uint64_t src_idx = ((r + i) % s->cap_frames) * ch;
    memcpy(&dst[i * ch], &s->ring[src_idx], (size_t)ch * sizeof(float));
  }
  if (to_read < (uint64_t)frames) {
    memset(&dst[to_read * ch], 0, (size_t)((uint64_t)frames - to_read) * ch * sizeof(float));
    if (to_read == 0) {
      mbt_add_u64(&s->underrun_count, 1);
    }
  }
  mbt_store_u64(&s->read_frame, r + to_read);
  mbt_add_u64(&s->frames_rendered, (uint64_t)frames);
}

static void mbt_sleep_ns(uint64_t ns) {
#if defined(_WIN32)
  DWORD ms = (DWORD)(ns / 1000000ULL);
  if (ms == 0) ms = 1;
  Sleep(ms);
#else
  struct timespec ts;
  ts.tv_sec = (time_t)(ns / 1000000000ULL);
  ts.tv_nsec = (long)(ns % 1000000000ULL);
  nanosleep(&ts, NULL);
#endif
}

/* Generic monotonic-clock pacing thread (fallback sink when hardware device is absent) */
#if defined(_WIN32)
static DWORD WINAPI mbt_pacing_thread_fn(LPVOID arg)
#else
static void *mbt_pacing_thread_fn(void *arg)
#endif
{
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)arg;
  uint32_t block = (uint32_t)s->frames_per_buffer;
  if (block < 128) block = 128;
  if (block > 2048) block = 2048;
  float *tmp = (float *)calloc((size_t)block * (size_t)s->channels, sizeof(float));
  uint64_t sleep_ns = (uint64_t)((double)block * 1e9 / (s->sample_rate > 0.0 ? s->sample_rate : 48000.0));
  if (sleep_ns < 1000000ULL) sleep_ns = 1000000ULL;

  while (!mbt_load_i32(&s->stop_requested)) {
    if (mbt_load_i32(&s->running) && tmp != NULL) {
      mbt_ring_drain(s, tmp, block);
      mbt_monitor_push(s, tmp, block);
    }
    mbt_sleep_ns(sleep_ns);
  }
  free(tmp);
#if defined(_WIN32)
  return 0;
#else
  return NULL;
#endif
}

/* ===================== Apple CoreAudio (macOS / iOS / tvOS / visionOS) ===================== */
#if defined(__APPLE__) && !TARGET_OS_WATCH
static OSStatus mbt_coreaudio_render_cb(
    void *inRefCon,
    AudioUnitRenderActionFlags *ioActionFlags,
    const AudioTimeStamp *inTimeStamp,
    UInt32 inBusNumber,
    UInt32 inNumberFrames,
    AudioBufferList *ioData) {
  (void)ioActionFlags;
  (void)inTimeStamp;
  (void)inBusNumber;
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)inRefCon;
  if (ioData == NULL || ioData->mNumberBuffers == 0) {
    return noErr;
  }
  float *out = (float *)ioData->mBuffers[0].mData;
  if (out == NULL) {
    return noErr;
  }
  mbt_ring_drain(s, out, (uint32_t)inNumberFrames);
  mbt_monitor_push(s, out, (uint32_t)inNumberFrames);
  return noErr;
}

static int mbt_open_apple_audiounit(MbtNativeAudioStream *s) {
  const char *force = getenv("MBT_WEBAUDIO_BACKEND");
  if (force != NULL && strcmp(force, "null") == 0) {
    return 0;
  }
  AudioComponentDescription desc;
  memset(&desc, 0, sizeof(desc));
  desc.componentType = kAudioUnitType_Output;
#if TARGET_OS_OSX
  desc.componentSubType = kAudioUnitSubType_DefaultOutput;
#else
  desc.componentSubType = kAudioUnitSubType_RemoteIO;
#endif
  desc.componentManufacturer = kAudioUnitManufacturer_Apple;

  AudioComponent comp = AudioComponentFindNext(NULL, &desc);
  if (comp == NULL) {
    return 0;
  }
  AudioUnit au = NULL;
  if (AudioComponentInstanceNew(comp, &au) != noErr || au == NULL) {
    return 0;
  }

  AudioStreamBasicDescription asbd;
  memset(&asbd, 0, sizeof(asbd));
  asbd.mSampleRate = s->sample_rate;
  asbd.mFormatID = kAudioFormatLinearPCM;
  asbd.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked;
  asbd.mBytesPerPacket = (UInt32)(s->channels * (int32_t)sizeof(float));
  asbd.mFramesPerPacket = 1;
  asbd.mBytesPerFrame = (UInt32)(s->channels * (int32_t)sizeof(float));
  asbd.mChannelsPerFrame = (UInt32)s->channels;
  asbd.mBitsPerChannel = 32;

  OSStatus st = AudioUnitSetProperty(
      au, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
      &asbd, sizeof(asbd));
  if (st != noErr) {
    AudioComponentInstanceDispose(au);
    return 0;
  }

  AURenderCallbackStruct cb;
  cb.inputProc = mbt_coreaudio_render_cb;
  cb.inputProcRefCon = s;
  st = AudioUnitSetProperty(
      au, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
      &cb, sizeof(cb));
  if (st != noErr) {
    AudioComponentInstanceDispose(au);
    return 0;
  }

  st = AudioUnitInitialize(au);
  if (st != noErr) {
    AudioComponentInstanceDispose(au);
    return 0;
  }
  s->audio_unit = au;
  s->au_initialized = 1;
#if TARGET_OS_OSX
  s->backend_kind = MBT_BACKEND_COREAUDIO;
#else
  s->backend_kind = MBT_BACKEND_COREAUDIO_REMOTEIO;
#endif
  return 1;
}
#endif

/* ===================== Linux PulseAudio / ALSA (lazy dlopen) ===================== */
#if defined(__linux__) && !defined(__ANDROID__)
static void *mbt_linux_writer_thread(void *arg) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)arg;
  uint32_t block = (uint32_t)s->frames_per_buffer;
  if (block < 128) block = 128;
  if (block > 1024) block = 1024;
  float *tmp = (float *)calloc((size_t)block * (size_t)s->channels, sizeof(float));
  size_t bytes = (size_t)block * (size_t)s->channels * sizeof(float);

  while (!mbt_load_i32(&s->stop_requested)) {
    if (!mbt_load_i32(&s->running) || tmp == NULL) {
      mbt_sleep_ns(5000000ULL);
      continue;
    }
    mbt_ring_drain(s, tmp, block);
    if (s->backend_kind == MBT_BACKEND_PULSEAUDIO && s->pa_stream != NULL && s->pa_write != NULL) {
      int err = 0;
      if (s->pa_write(s->pa_stream, tmp, bytes, &err) >= 0) {
        mbt_monitor_push(s, tmp, block);
      } else {
        mbt_sleep_ns(5000000ULL);
      }
    } else if (s->backend_kind == MBT_BACKEND_ALSA && s->alsa_pcm != NULL && s->alsa_writei != NULL) {
      long wr = s->alsa_writei(s->alsa_pcm, tmp, (unsigned long)block);
      if (wr < 0 && s->alsa_recover != NULL) {
        s->alsa_recover(s->alsa_pcm, (int)wr, 1);
      } else {
        mbt_monitor_push(s, tmp, block);
      }
    } else {
      mbt_monitor_push(s, tmp, block);
      mbt_sleep_ns(5000000ULL);
    }
  }
  free(tmp);
  return NULL;
}

static int mbt_open_linux_pulse(MbtNativeAudioStream *s) {
  void *dl = dlopen("libpulse-simple.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (dl == NULL) dl = dlopen("libpulse-simple.so", RTLD_LAZY | RTLD_LOCAL);
  if (dl == NULL) return 0;

  fn_pa_simple_new p_new = (fn_pa_simple_new)dlsym(dl, "pa_simple_new");
  fn_pa_simple_write p_write = (fn_pa_simple_write)dlsym(dl, "pa_simple_write");
  fn_pa_simple_drain p_drain = (fn_pa_simple_drain)dlsym(dl, "pa_simple_drain");
  fn_pa_simple_free p_free = (fn_pa_simple_free)dlsym(dl, "pa_simple_free");
  if (!p_new || !p_write || !p_free) {
    dlclose(dl);
    return 0;
  }

  mbt_pa_sample_spec ss;
  ss.format = 5; /* PA_SAMPLE_FLOAT32LE */
  ss.rate = (uint32_t)(s->sample_rate + 0.5);
  ss.channels = (uint8_t)s->channels;

  mbt_pa_buffer_attr attr;
  uint32_t block_bytes = (uint32_t)(s->frames_per_buffer * s->channels * (int32_t)sizeof(float));
  attr.maxlength = (uint32_t)-1;
  attr.tlength = block_bytes * 4;
  attr.prebuf = (uint32_t)-1;
  attr.minreq = (uint32_t)-1;
  attr.fragsize = (uint32_t)-1;

  int err = 0;
  pa_simple *pa = p_new(NULL, "mbt-webaudio", 1 /* PA_STREAM_PLAYBACK */, NULL,
                        "playback", &ss, NULL, &attr, &err);
  if (pa == NULL) {
    dlclose(dl);
    return 0;
  }

  s->pa_dl = dl;
  s->pa_stream = pa;
  s->pa_write = p_write;
  s->pa_drain = p_drain;
  s->pa_free = p_free;
  s->backend_kind = MBT_BACKEND_PULSEAUDIO;
  if (pthread_create(&s->thread_handle, NULL, mbt_linux_writer_thread, s) == 0) {
    s->has_thread = 1;
    return 1;
  }
  p_free(pa);
  dlclose(dl);
  s->pa_stream = NULL;
  s->pa_dl = NULL;
  return 0;
}

static int mbt_open_linux_alsa(MbtNativeAudioStream *s) {
  void *dl = dlopen("libasound.so.2", RTLD_LAZY | RTLD_LOCAL);
  if (dl == NULL) dl = dlopen("libasound.so", RTLD_LAZY | RTLD_LOCAL);
  if (dl == NULL) return 0;

  fn_snd_pcm_open p_open = (fn_snd_pcm_open)dlsym(dl, "snd_pcm_open");
  fn_snd_pcm_set_params p_set = (fn_snd_pcm_set_params)dlsym(dl, "snd_pcm_set_params");
  fn_snd_pcm_writei p_writei = (fn_snd_pcm_writei)dlsym(dl, "snd_pcm_writei");
  fn_snd_pcm_recover p_recover = (fn_snd_pcm_recover)dlsym(dl, "snd_pcm_recover");
  fn_snd_pcm_close p_close = (fn_snd_pcm_close)dlsym(dl, "snd_pcm_close");
  if (!p_open || !p_set || !p_writei || !p_close) {
    dlclose(dl);
    return 0;
  }

  snd_pcm_t *pcm = NULL;
  if (p_open(&pcm, "default", 0 /* SND_PCM_STREAM_PLAYBACK */, 0) < 0 || pcm == NULL) {
    dlclose(dl);
    return 0;
  }
  /* SND_PCM_FORMAT_FLOAT_LE = 14, SND_PCM_ACCESS_RW_INTERLEAVED = 3 */
  if (p_set(pcm, 14, 3, (unsigned int)s->channels, (unsigned int)(s->sample_rate + 0.5), 1, 50000) < 0) {
    p_close(pcm);
    dlclose(dl);
    return 0;
  }

  s->alsa_dl = dl;
  s->alsa_pcm = pcm;
  s->alsa_writei = p_writei;
  s->alsa_recover = p_recover;
  s->alsa_close = p_close;
  s->backend_kind = MBT_BACKEND_ALSA;
  if (pthread_create(&s->thread_handle, NULL, mbt_linux_writer_thread, s) == 0) {
    s->has_thread = 1;
    return 1;
  }
  p_close(pcm);
  dlclose(dl);
  s->alsa_pcm = NULL;
  s->alsa_dl = NULL;
  return 0;
}
#endif

/* ===================== Android AAudio (lazy dlopen) ===================== */
#if defined(__ANDROID__)
static int32_t mbt_aaudio_data_cb(
    AAudioStream *stream, void *userData, void *audioData, int32_t numFrames) {
  (void)stream;
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)userData;
  float *out = (float *)audioData;
  if (out != NULL && numFrames > 0) {
    mbt_ring_drain(s, out, (uint32_t)numFrames);
    mbt_monitor_push(s, out, (uint32_t)numFrames);
  }
  return 0; /* AAUDIO_CALLBACK_RESULT_CONTINUE */
}

static int mbt_open_android_aaudio(MbtNativeAudioStream *s) {
  const char *force = getenv("MBT_WEBAUDIO_BACKEND");
  if (force != NULL && strcmp(force, "null") == 0) return 0;

  void *dl = dlopen("libaaudio.so", RTLD_LAZY | RTLD_LOCAL);
  if (dl == NULL) return 0;

  fn_AAudio_createStreamBuilder p_create =
      (fn_AAudio_createStreamBuilder)dlsym(dl, "AAudio_createStreamBuilder");
  fn_AAudioStreamBuilder_setFormat p_fmt =
      (fn_AAudioStreamBuilder_setFormat)dlsym(dl, "AAudioStreamBuilder_setFormat");
  fn_AAudioStreamBuilder_setChannelCount p_ch =
      (fn_AAudioStreamBuilder_setChannelCount)dlsym(dl, "AAudioStreamBuilder_setChannelCount");
  fn_AAudioStreamBuilder_setSampleRate p_sr =
      (fn_AAudioStreamBuilder_setSampleRate)dlsym(dl, "AAudioStreamBuilder_setSampleRate");
  fn_AAudioStreamBuilder_setPerformanceMode p_perf =
      (fn_AAudioStreamBuilder_setPerformanceMode)dlsym(dl, "AAudioStreamBuilder_setPerformanceMode");
  fn_AAudioStreamBuilder_setDataCallback p_cb =
      (fn_AAudioStreamBuilder_setDataCallback)dlsym(dl, "AAudioStreamBuilder_setDataCallback");
  fn_AAudioStreamBuilder_openStream p_open =
      (fn_AAudioStreamBuilder_openStream)dlsym(dl, "AAudioStreamBuilder_openStream");
  fn_AAudioStreamBuilder_delete p_del =
      (fn_AAudioStreamBuilder_delete)dlsym(dl, "AAudioStreamBuilder_delete");
  fn_AAudioStream_requestStart p_start =
      (fn_AAudioStream_requestStart)dlsym(dl, "AAudioStream_requestStart");
  fn_AAudioStream_requestPause p_pause =
      (fn_AAudioStream_requestPause)dlsym(dl, "AAudioStream_requestPause");
  fn_AAudioStream_close p_close =
      (fn_AAudioStream_close)dlsym(dl, "AAudioStream_close");

  if (!p_create || !p_fmt || !p_ch || !p_sr || !p_cb || !p_open || !p_del || !p_start || !p_pause || !p_close) {
    dlclose(dl);
    return 0;
  }

  AAudioStreamBuilder *b = NULL;
  if (p_create(&b) != 0 || b == NULL) {
    dlclose(dl);
    return 0;
  }
  p_fmt(b, 2 /* AAUDIO_FORMAT_PCM_FLOAT */);
  p_ch(b, s->channels);
  p_sr(b, (int32_t)(s->sample_rate + 0.5));
  if (p_perf) p_perf(b, 12 /* AAUDIO_PERFORMANCE_MODE_LOW_LATENCY */);
  p_cb(b, mbt_aaudio_data_cb, s);

  AAudioStream *st = NULL;
  int32_t rc = p_open(b, &st);
  p_del(b);
  if (rc != 0 || st == NULL) {
    dlclose(dl);
    return 0;
  }

  s->aa_dl = dl;
  s->aa_stream = st;
  s->aa_start = p_start;
  s->aa_pause = p_pause;
  s->aa_close = p_close;
  s->backend_kind = MBT_BACKEND_AAUDIO;
  return 1;
}
#endif

/* ===================== Stream teardown & Perceus finalizer ===================== */
static void mbt_webaudio_stream_shutdown(MbtNativeAudioStream *s) {
  if (s == NULL) return;
  if (mbt_load_i32(&s->closed)) return;
  mbt_store_i32(&s->running, 0);
  mbt_store_i32(&s->stop_requested, 1);
  mbt_store_i32(&s->closed, 1);

#if defined(__APPLE__) && !TARGET_OS_WATCH
  if (s->audio_unit != NULL) {
    if (s->au_started) {
      AudioOutputUnitStop(s->audio_unit);
      s->au_started = 0;
    }
    if (s->au_initialized) {
      AudioUnitUninitialize(s->audio_unit);
      s->au_initialized = 0;
    }
    AudioComponentInstanceDispose(s->audio_unit);
    s->audio_unit = NULL;
  }
#endif

#if defined(__ANDROID__)
  if (s->aa_stream != NULL) {
    if (s->aa_pause) s->aa_pause(s->aa_stream);
    if (s->aa_close) s->aa_close(s->aa_stream);
    s->aa_stream = NULL;
  }
  if (s->aa_dl != NULL) {
    dlclose(s->aa_dl);
    s->aa_dl = NULL;
  }
#endif

  if (s->has_thread) {
#if defined(_WIN32)
    WaitForSingleObject(s->thread_handle, 2000);
    CloseHandle(s->thread_handle);
    s->thread_handle = NULL;
#else
    pthread_join(s->thread_handle, NULL);
#endif
    s->has_thread = 0;
  }

#if defined(__linux__) && !defined(__ANDROID__)
  if (s->pa_stream != NULL && s->pa_free != NULL) {
    s->pa_free(s->pa_stream);
    s->pa_stream = NULL;
  }
  if (s->pa_dl != NULL) {
    dlclose(s->pa_dl);
    s->pa_dl = NULL;
  }
  if (s->alsa_pcm != NULL && s->alsa_close != NULL) {
    s->alsa_close(s->alsa_pcm);
    s->alsa_pcm = NULL;
  }
  if (s->alsa_dl != NULL) {
    dlclose(s->alsa_dl);
    s->alsa_dl = NULL;
  }
#endif
}

static void mbt_webaudio_stream_finalize(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  mbt_webaudio_stream_shutdown(s);
  free(s->ring);
  s->ring = NULL;
  free(s->mon_ring);
  s->mon_ring = NULL;
  /* NEVER call free(obj): MoonBit Perceus owns the external object storage. */
}

static int mbt_start_pacing_fallback(MbtNativeAudioStream *s, int32_t kind) {
  s->backend_kind = kind;
#if defined(_WIN32)
  HANDLE h = CreateThread(NULL, 0, mbt_pacing_thread_fn, s, 0, NULL);
  if (h != NULL) {
    s->thread_handle = h;
    s->has_thread = 1;
    return 1;
  }
  return 0;
#else
  if (pthread_create(&s->thread_handle, NULL, mbt_pacing_thread_fn, s) == 0) {
    s->has_thread = 1;
    return 1;
  }
  return 0;
#endif
}

/* ===================== MoonBit FFI Entry Points ===================== */

void *mbt_webaudio_stream_open(double sample_rate, int32_t channels, int32_t frames_per_buffer) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)moonbit_make_external_object(
      mbt_webaudio_stream_finalize, sizeof(MbtNativeAudioStream));
  memset(s, 0, sizeof(MbtNativeAudioStream));
  if (sample_rate < 8000.0 || sample_rate > 384000.0) sample_rate = 48000.0;
  if (channels < 1) channels = 1;
  if (channels > 8) channels = 8;
  if (frames_per_buffer < 64) frames_per_buffer = 256;

  s->sample_rate = sample_rate;
  s->channels = channels;
  s->frames_per_buffer = frames_per_buffer;

  uint64_t cap = (uint64_t)frames_per_buffer * 16ULL;
  if (cap < 16384ULL) cap = 16384ULL;
  s->cap_frames = cap;
  s->ring = (float *)calloc((size_t)(cap * (uint64_t)channels), sizeof(float));

  int opened = 0;
#if defined(__APPLE__)
#if TARGET_OS_WATCH
  opened = mbt_start_pacing_fallback(s, MBT_BACKEND_WATCHOS_NULL);
#else
  opened = mbt_open_apple_audiounit(s);
  if (!opened) {
    opened = mbt_start_pacing_fallback(s, MBT_BACKEND_COREAUDIO_NULL);
  }
#endif
#elif defined(__ANDROID__)
  opened = mbt_open_android_aaudio(s);
  if (!opened) {
    opened = mbt_start_pacing_fallback(s, MBT_BACKEND_ANDROID_NULL);
  }
#elif defined(__linux__)
  const char *force = getenv("MBT_WEBAUDIO_BACKEND");
  if (force != NULL && strcmp(force, "null") == 0) {
    opened = mbt_start_pacing_fallback(s, MBT_BACKEND_LINUX_NULL);
  } else if (force != NULL && strcmp(force, "alsa") == 0) {
    opened = mbt_open_linux_alsa(s);
    if (!opened) opened = mbt_start_pacing_fallback(s, MBT_BACKEND_LINUX_NULL);
  } else {
    opened = mbt_open_linux_pulse(s);
    if (!opened) opened = mbt_open_linux_alsa(s);
    if (!opened) opened = mbt_start_pacing_fallback(s, MBT_BACKEND_LINUX_NULL);
  }
#elif defined(_WIN32)
  opened = mbt_start_pacing_fallback(s, MBT_BACKEND_WIN32_NULL);
#else
  opened = mbt_start_pacing_fallback(s, MBT_BACKEND_NULL);
#endif
  (void)opened;
  return s;
}

int32_t mbt_webaudio_stream_start(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL || mbt_load_i32(&s->closed)) return -1;
  mbt_store_i32(&s->running, 1);
#if defined(__APPLE__) && !TARGET_OS_WATCH
  if (s->audio_unit != NULL && !s->au_started) {
    if (AudioOutputUnitStart(s->audio_unit) == noErr) {
      s->au_started = 1;
    } else {
      /* Fallback to pacing thread if Simulator/headless host rejects AudioOutputUnitStart */
      AudioUnitUninitialize(s->audio_unit);
      AudioComponentInstanceDispose(s->audio_unit);
      s->audio_unit = NULL;
      s->au_initialized = 0;
      mbt_start_pacing_fallback(s, MBT_BACKEND_COREAUDIO_NULL);
    }
  }
#elif defined(__ANDROID__)
  if (s->aa_stream != NULL && s->aa_start != NULL) {
    if (s->aa_start(s->aa_stream) != 0) {
      s->aa_close(s->aa_stream);
      s->aa_stream = NULL;
      mbt_start_pacing_fallback(s, MBT_BACKEND_ANDROID_NULL);
    }
  }
#endif
  return 0;
}

int32_t mbt_webaudio_stream_pause(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL || mbt_load_i32(&s->closed)) return -1;
  mbt_store_i32(&s->running, 0);
#if defined(__APPLE__) && !TARGET_OS_WATCH
  if (s->audio_unit != NULL && s->au_started) {
    AudioOutputUnitStop(s->audio_unit);
    s->au_started = 0;
  }
#elif defined(__ANDROID__)
  if (s->aa_stream != NULL && s->aa_pause != NULL) {
    s->aa_pause(s->aa_stream);
  }
#endif
  return 0;
}

void mbt_webaudio_stream_close(void *obj) {
  mbt_webaudio_stream_shutdown((MbtNativeAudioStream *)obj);
}

int32_t mbt_webaudio_stream_write_f32(
    void *obj, const float *samples, int32_t offset_floats, int32_t frame_count) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL || s->ring == NULL || mbt_load_i32(&s->closed) || frame_count <= 0) {
    return 0;
  }
  uint64_t w = mbt_load_u64(&s->write_frame);
  uint64_t r = mbt_load_u64(&s->read_frame);
  uint64_t used = (w >= r) ? (w - r) : 0;
  if (used >= s->cap_frames) {
    return 0;
  }
  uint64_t free_frames = s->cap_frames - used;
  uint64_t n = ((uint64_t)frame_count < free_frames) ? (uint64_t)frame_count : free_frames;
  uint32_t ch = (uint32_t)s->channels;
  const float *src = samples + offset_floats;
  for (uint64_t i = 0; i < n; i++) {
    uint64_t dst_idx = ((w + i) % s->cap_frames) * ch;
    memcpy(&s->ring[dst_idx], &src[i * ch], (size_t)ch * sizeof(float));
  }
  mbt_store_u64(&s->write_frame, w + n);
  return (int32_t)n;
}

int32_t mbt_webaudio_stream_write_f32_bytes(
    void *obj, const uint8_t *bytes, int32_t byte_offset, int32_t byte_len) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL || s->ring == NULL || mbt_load_i32(&s->closed) || byte_len <= 0) {
    return 0;
  }
  int32_t frame_bytes = s->channels * (int32_t)sizeof(float);
  if (frame_bytes <= 0) return 0;
  int32_t frame_count = byte_len / frame_bytes;
  if (frame_count <= 0) return 0;
  uint64_t w = mbt_load_u64(&s->write_frame);
  uint64_t r = mbt_load_u64(&s->read_frame);
  uint64_t used = (w >= r) ? (w - r) : 0;
  if (used >= s->cap_frames) {
    return 0;
  }
  uint64_t free_frames = s->cap_frames - used;
  uint64_t n = ((uint64_t)frame_count < free_frames) ? (uint64_t)frame_count : free_frames;
  uint32_t ch = (uint32_t)s->channels;
  const uint8_t *src = bytes + byte_offset;
  for (uint64_t i = 0; i < n; i++) {
    uint64_t dst_idx = ((w + i) % s->cap_frames) * ch;
    memcpy(&s->ring[dst_idx], src + i * (uint64_t)frame_bytes, (size_t)frame_bytes);
  }
  mbt_store_u64(&s->write_frame, w + n);
  return (int32_t)n;
}

int32_t mbt_webaudio_stream_queued_frames(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL) return 0;
  uint64_t w = mbt_load_u64(&s->write_frame);
  uint64_t r = mbt_load_u64(&s->read_frame);
  return (w >= r) ? (int32_t)(w - r) : 0;
}

int32_t mbt_webaudio_stream_capacity_frames(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  return s ? (int32_t)s->cap_frames : 0;
}

int64_t mbt_webaudio_stream_frames_rendered(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  return s ? (int64_t)mbt_load_u64(&s->frames_rendered) : 0;
}

int64_t mbt_webaudio_stream_underrun_count(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  return s ? (int64_t)mbt_load_u64(&s->underrun_count) : 0;
}

int32_t mbt_webaudio_stream_backend_kind(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  return s ? s->backend_kind : MBT_BACKEND_NULL;
}

double mbt_webaudio_stream_sample_rate(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  return s ? s->sample_rate : 0.0;
}

int32_t mbt_webaudio_stream_channels(void *obj) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  return s ? s->channels : 0;
}

void mbt_webaudio_stream_enable_monitor(void *obj, int32_t cap_frames) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL || mbt_load_i32(&s->closed)) return;
  if (cap_frames < 1024) cap_frames = 1024;
  if (mbt_load_i32(&s->mon_ready)) return;
  s->mon_ring = (float *)calloc((size_t)cap_frames * (size_t)s->channels, sizeof(float));
  if (s->mon_ring != NULL) {
    s->mon_cap_frames = (uint64_t)cap_frames;
    mbt_store_u64(&s->mon_write_frame, 0);
    mbt_store_u64(&s->mon_read_frame, 0);
    mbt_store_i32(&s->mon_ready, 1);
  }
}

int32_t mbt_webaudio_stream_read_monitored_f32(void *obj, float *dst, int32_t max_samples) {
  MbtNativeAudioStream *s = (MbtNativeAudioStream *)obj;
  if (s == NULL || !mbt_load_i32(&s->mon_ready) || s->mon_ring == NULL || max_samples <= 0) {
    return 0;
  }
  uint32_t ch = (uint32_t)s->channels;
  uint64_t max_frames = (uint64_t)max_samples / ch;
  uint64_t w = mbt_load_u64(&s->mon_write_frame);
  uint64_t r = mbt_load_u64(&s->mon_read_frame);
  uint64_t avail = (w >= r) ? (w - r) : 0;
  uint64_t n = (avail < max_frames) ? avail : max_frames;
  for (uint64_t i = 0; i < n; i++) {
    uint64_t src_idx = ((r + i) % s->mon_cap_frames) * ch;
    memcpy(&dst[i * ch], &s->mon_ring[src_idx], (size_t)ch * sizeof(float));
  }
  mbt_store_u64(&s->mon_read_frame, r + n);
  return (int32_t)(n * ch);
}

void mbt_webaudio_sleep_ms(int32_t ms) {
  if (ms <= 0) return;
  mbt_sleep_ns((uint64_t)ms * 1000000ULL);
}
