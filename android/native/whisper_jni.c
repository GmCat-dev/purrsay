// Purrsay for Android: the bridge between the app (Java) and whisper.cpp (listening, on the phone).
#include <jni.h>
#include <stdlib.h>
#include <string.h>
#include <android/log.h>
#include "whisper.h"

#define TAG "PurrsayWhisper"

JNIEXPORT jlong JNICALL Java_io_gmcat_purrsay_Whisper_load(JNIEnv *env, jclass cls, jstring path) {
  (void)cls;
  const char *p = (*env)->GetStringUTFChars(env, path, NULL);
  struct whisper_context_params cp = whisper_context_default_params();
  cp.use_gpu = false;
  struct whisper_context *ctx = whisper_init_from_file_with_params(p, cp);
  (*env)->ReleaseStringUTFChars(env, path, p);
  if (!ctx) __android_log_print(ANDROID_LOG_ERROR, TAG, "could not load the listening model");
  return (jlong)(intptr_t)ctx;
}

JNIEXPORT void JNICALL Java_io_gmcat_purrsay_Whisper_free(JNIEnv *env, jclass cls, jlong h) {
  (void)env; (void)cls;
  if (h) whisper_free((struct whisper_context *)(intptr_t)h);
}

// samples: 16 kHz mono floats; prompt: words that may come up (or null); audioCtx: 0 = full 30 s window
JNIEXPORT jstring JNICALL Java_io_gmcat_purrsay_Whisper_transcribe(JNIEnv *env, jclass cls, jlong h, jfloatArray samples,
                                                                     jint threads, jstring prompt, jint audioCtx) {
  (void)cls;
  struct whisper_context *ctx = (struct whisper_context *)(intptr_t)h;
  if (!ctx) return NULL;
  struct whisper_full_params wp = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
  wp.n_threads = threads;
  wp.language = "en";
  wp.translate = false;
  wp.no_timestamps = true;
  wp.print_progress = false;
  wp.print_realtime = false;
  wp.print_special = false;
  wp.print_timestamps = false;
  wp.suppress_nst = true;
  wp.audio_ctx = audioCtx;
  const char *pr = prompt ? (*env)->GetStringUTFChars(env, prompt, NULL) : NULL;
  wp.initial_prompt = pr;
  jsize n = (*env)->GetArrayLength(env, samples);
  jfloat *data = (*env)->GetFloatArrayElements(env, samples, NULL);
  int rc = whisper_full(ctx, wp, data, n);
  (*env)->ReleaseFloatArrayElements(env, samples, data, JNI_ABORT);
  if (pr) (*env)->ReleaseStringUTFChars(env, prompt, pr);
  if (rc != 0) return NULL;
  size_t cap = 4096, len = 0;
  char *out = malloc(cap);
  if (!out) return NULL;
  out[0] = 0;
  int segs = whisper_full_n_segments(ctx);
  for (int i = 0; i < segs; i++) {
    const char *t = whisper_full_get_segment_text(ctx, i);
    size_t tl = strlen(t);
    if (len + tl + 2 > cap) { cap = (len + tl + 2) * 2; char *o2 = realloc(out, cap); if (!o2) { free(out); return NULL; } out = o2; }
    memcpy(out + len, t, tl); len += tl; out[len++] = '\n'; out[len] = 0;
  }
  jstring r = (*env)->NewStringUTF(env, out);
  free(out);
  return r;
}
