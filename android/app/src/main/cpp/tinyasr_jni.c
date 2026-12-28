// What TinyAsr.kt calls. Text goes over as UTF-8 bytes: JNI's own strings are not UTF-8.
#include <jni.h>
#include <string.h>
#include "tinyasr.h"
#include "tinylid.h"

#define NATIVE(type, name) JNIEXPORT type JNICALL Java_so_dou_bilingual_speech_TinyAsr_##name

static void fail(JNIEnv *env, const char *message) {
    // The library's messages are ASCII except for language names it was given.
    (*env)->ThrowNew(env, (*env)->FindClass(env, "java/lang/IllegalStateException"), message);
}

static jbyteArray bytes(JNIEnv *env, const char *text) {
    jsize n = (jsize) strlen(text);
    jbyteArray out = (*env)->NewByteArray(env, n);
    if (out) (*env)->SetByteArrayRegion(env, out, 0, n, (const jbyte *) text);
    return out;
}

NATIVE(jlong, load)(JNIEnv *env, jobject self, jstring model, jstring vad, jint threads) {
    char err[512] = "";
    const char *m = (*env)->GetStringUTFChars(env, model, NULL);
    const char *v = (*env)->GetStringUTFChars(env, vad, NULL);
    tinyasr_models *models = m && v ? tinyasr_load_file(m, v, err, sizeof err) : NULL;
    if (m) (*env)->ReleaseStringUTFChars(env, model, m);
    if (v) (*env)->ReleaseStringUTFChars(env, vad, v);
    if (!models) { fail(env, err); return 0; }
    tinyasr_set_threads(models, (uint32_t) threads);
    return (jlong) (intptr_t) models;
}

NATIVE(void, free)(JNIEnv *env, jobject self, jlong models) {
    tinyasr_free((tinyasr_models *) (intptr_t) models);
}

// A JSON array of arrays, each a piece of the recording.
NATIVE(jobjectArray, recognize)(JNIEnv *env, jobject self, jlong models, jstring lang,
                                jbyteArray hints, jfloatArray audio) {
    char err[512] = "";
    const char *l = (*env)->GetStringUTFChars(env, lang, NULL);
    if (!l) return NULL;
    tinyasr_file *file = tinyasr_file_new((tinyasr_models *) (intptr_t) models, l, 0, err, sizeof err);
    (*env)->ReleaseStringUTFChars(env, lang, l);
    if (!file) { fail(env, err); return NULL; }
    jbyte *words = (*env)->GetByteArrayElements(env, hints, NULL);
    if (words) {
        // As a "description": in a "title" the library would also pair up neighbouring words.
        if (words[0]) tinyasr_file_set_context(file, NULL, (const char *) words, NULL, 0);
        (*env)->ReleaseByteArrayElements(env, hints, words, JNI_ABORT);
    }
    jsize n = (*env)->GetArrayLength(env, audio);
    jfloat *pcm = (*env)->GetFloatArrayElements(env, audio, NULL);
    jobjectArray out = NULL;
    if (pcm) {
        tinyasr_file_push(file, pcm, (size_t) n);
        (*env)->ReleaseFloatArrayElements(env, audio, pcm, JNI_ABORT);
        tinyasr_file_finish(file);
        jclass list = (*env)->FindClass(env, "java/util/ArrayList");
        jobject pieces = (*env)->NewObject(env, list, (*env)->GetMethodID(env, list, "<init>", "()V"));
        jmethodID add = (*env)->GetMethodID(env, list, "add", "(Ljava/lang/Object;)Z");
        jmethodID toArray = (*env)->GetMethodID(env, list, "toArray", "([Ljava/lang/Object;)[Ljava/lang/Object;");
        const char *json;
        while (!(*env)->ExceptionCheck(env) && (json = tinyasr_file_next(file))) {
            jbyteArray piece = bytes(env, json);
            if (!piece) break;
            (*env)->CallBooleanMethod(env, pieces, add, piece);
            (*env)->DeleteLocalRef(env, piece);
        }
        if (!(*env)->ExceptionCheck(env)) {
            jobjectArray empty = (*env)->NewObjectArray(env, 0, (*env)->FindClass(env, "[B"), NULL);
            out = (*env)->CallObjectMethod(env, pieces, toArray, empty);
        }
    }
    tinyasr_file_free(file);
    return out;
}

NATIVE(jlong, loadDetector)(JNIEnv *env, jobject self, jbyteArray model, jbyteArray vad, jint threads) {
    jbyte *m = (*env)->GetByteArrayElements(env, model, NULL);
    jbyte *v = (*env)->GetByteArrayElements(env, vad, NULL);
    TinylidModel *lid = m && v ? tinylid_load((const uint8_t *) m, (size_t) (*env)->GetArrayLength(env, model)) : NULL;
    if (lid && tinylid_set_vad(lid, (const uint8_t *) v, (size_t) (*env)->GetArrayLength(env, vad)) != 0) {
        tinylid_free(lid);
        lid = NULL;
    }
    if (m) (*env)->ReleaseByteArrayElements(env, model, m, JNI_ABORT);
    if (v) (*env)->ReleaseByteArrayElements(env, vad, v, JNI_ABORT);
    if (!lid) { if (!(*env)->ExceptionCheck(env)) fail(env, "tinylid"); return 0; }
    tinylid_set_threads(lid, (uint32_t) threads);
    return (jlong) (intptr_t) lid;
}

NATIVE(void, freeDetector)(JNIEnv *env, jobject self, jlong lid) {
    tinylid_free((TinylidModel *) (intptr_t) lid);
}

// Which of the comma-separated codes is spoken; null when no speech is heard.
NATIVE(jstring, detect)(JNIEnv *env, jobject self, jlong lid, jstring candidates, jfloatArray audio) {
    char lang[32] = "";
    const char *c = (*env)->GetStringUTFChars(env, candidates, NULL);
    jfloat *pcm = c ? (*env)->GetFloatArrayElements(env, audio, NULL) : NULL;
    int found = 0;
    if (pcm) {
        found = tinylid_detect((TinylidModel *) (intptr_t) lid, pcm, (size_t) (*env)->GetArrayLength(env, audio), c,
                               lang, sizeof lang, NULL);
        (*env)->ReleaseFloatArrayElements(env, audio, pcm, JNI_ABORT);
    }
    if (c) (*env)->ReleaseStringUTFChars(env, candidates, c);
    return found == 1 ? (*env)->NewStringUTF(env, lang) : NULL;
}
