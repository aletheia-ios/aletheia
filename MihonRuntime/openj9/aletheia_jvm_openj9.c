#include "aletheia_jvm.h"

#include <dlfcn.h>
#include <jni.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define BRIDGE "oneechan/host/embedded/EmbeddedBridge"

struct ajvm {
    JavaVM *java_vm;
    jclass bridge;
    jmethodID start;
    jmethodID call;
    jmethodID fetch_result;
};

typedef jint (JNICALL *create_vm_fn)(JavaVM **, void **, void *);

static ajvm_callbacks callbacks;
static pthread_mutex_t call_lock = PTHREAD_MUTEX_INITIALIZER;
static int created;
static __thread int in_callback;

static void set_error(char **error_out, const char *message) {
    if (error_out) {
        *error_out = strdup(message);
    }
}

static void set_error_format(char **error_out, const char *format, const char *detail) {
    if (!error_out) {
        return;
    }

    size_t size = strlen(format) + strlen(detail) + 1;
    char *message = malloc(size);
    snprintf(message, size, format, detail);
    *error_out = message;
}

static void native_complete(JNIEnv *env, jclass cls, jlong id, jbyteArray data) {
    jsize length = (*env)->GetArrayLength(env, data);
    jbyte *bytes = malloc(length ? (size_t)length : 1);
    (*env)->GetByteArrayRegion(env, data, 0, length, bytes);
    in_callback++;
    callbacks.complete(callbacks.context, id, (const uint8_t *)bytes, (size_t)length);
    in_callback--;
    free(bytes);
}

static void native_emit(JNIEnv *env, jclass cls, jbyteArray data) {
    jsize length = (*env)->GetArrayLength(env, data);
    jbyte *bytes = malloc(length ? (size_t)length : 1);
    (*env)->GetByteArrayRegion(env, data, 0, length, bytes);
    in_callback++;
    callbacks.emit(callbacks.context, (const uint8_t *)bytes, (size_t)length);
    in_callback--;
    free(bytes);
}

static void native_fetch(JNIEnv *env, jclass cls, jlong id, jbyteArray meta, jbyteArray body) {
    jsize meta_length = (*env)->GetArrayLength(env, meta);
    jbyte *meta_bytes = malloc(meta_length ? (size_t)meta_length : 1);
    (*env)->GetByteArrayRegion(env, meta, 0, meta_length, meta_bytes);

    jsize body_length = 0;
    jbyte *body_bytes = NULL;

    if (body) {
        body_length = (*env)->GetArrayLength(env, body);
        body_bytes = malloc(body_length ? (size_t)body_length : 1);
        (*env)->GetByteArrayRegion(env, body, 0, body_length, body_bytes);
    }

    in_callback++;
    callbacks.fetch(callbacks.context, id, (const uint8_t *)meta_bytes, (size_t)meta_length,
                    (const uint8_t *)body_bytes, (size_t)body_length);
    in_callback--;
    free(meta_bytes);
    free(body_bytes);
}

static void native_fetch_cancel(JNIEnv *env, jclass cls, jlong id) {
    in_callback++;
    callbacks.fetch_cancel(callbacks.context, id);
    in_callback--;
}

static create_vm_fn find_create_vm(const char *java_home) {
    create_vm_fn create = (create_vm_fn)dlsym(RTLD_DEFAULT, "JNI_CreateJavaVM");

    if (create) {
        return create;
    }

    const char *directories[] = {"lib/default", "lib/server"};

    for (int i = 0; i < 2; i++) {
        char path[2048];
        snprintf(path, sizeof path, "%s/%s/libjvm.dylib", java_home, directories[i]);
        void *handle = dlopen(path, RTLD_NOW | RTLD_GLOBAL);

        if (handle) {
            return (create_vm_fn)dlsym(handle, "JNI_CreateJavaVM");
        }
    }

    return NULL;
}

typedef struct {
    char *items[256];
    int count;
} options_list;

static void add_option(options_list *list, const char *text) {
    if (list->count < 256) {
        list->items[list->count++] = strdup(text);
    }
}

static const char *property_value(const char *properties, const char *key) {
    static char value[2048];
    size_t key_length = strlen(key);
    const char *line = properties;

    while (line && *line) {
        const char *end = strchr(line, '\n');
        size_t length = end ? (size_t)(end - line) : strlen(line);

        if (length > key_length && strncmp(line, key, key_length) == 0 && line[key_length] == '=') {
            size_t size = length - key_length - 1;
            size = size < sizeof value - 1 ? size : sizeof value - 1;
            memcpy(value, line + key_length + 1, size);
            value[size] = 0;
            return value;
        }

        line = end ? end + 1 : NULL;
    }

    return NULL;
}

static void expand_into(char *out, size_t capacity, const char *line, const char *data,
                        const char *cache, const char *tmp, const char *home) {
    const char *names[] = {"${dataDir}", "${cacheDir}", "${tmpDir}", "${javaHome}"};
    const char *values[] = {data, cache, tmp, home};
    out[0] = 0;

    for (const char *p = line; *p;) {
        int matched = 0;

        for (int i = 0; i < 4; i++) {
            size_t length = strlen(names[i]);

            if (strncmp(p, names[i], length) == 0) {
                strncat(out, values[i], capacity - strlen(out) - 1);
                p += length;
                matched = 1;
                break;
            }
        }

        if (!matched) {
            strncat(out, p, 1);
            p++;
        }
    }
}

static void read_options_file(options_list *list, const char *java_home, const char *data,
                              const char *cache, const char *tmp) {
    char path[2048];
    snprintf(path, sizeof path, "%s/lib/oneechan-jvm.options", java_home);
    FILE *file = fopen(path, "r");

    if (!file) {
        return;
    }

    char line[1024];

    while (fgets(line, sizeof line, file)) {
        char *start = line;

        while (*start == ' ' || *start == '\t') {
            start++;
        }

        char *end = start + strlen(start);

        while (end > start && (end[-1] == '\n' || end[-1] == '\r' || end[-1] == ' ')) {
            *--end = 0;
        }

        if (!*start || *start == '#') {
            continue;
        }

        char expanded[2048];
        expand_into(expanded, sizeof expanded, start, data, cache, tmp, java_home);
        add_option(list, expanded);
    }

    fclose(file);
}

static void describe_exception(JNIEnv *env, char **error_out) {
    jthrowable exception = (*env)->ExceptionOccurred(env);
    (*env)->ExceptionClear(env);
    char text[1024] = "java exception";

    if (exception) {
        jclass throwable = (*env)->FindClass(env, "java/lang/Throwable");
        jmethodID to_string = (*env)->GetMethodID(env, throwable, "toString", "()Ljava/lang/String;");
        jstring string = (jstring)(*env)->CallObjectMethod(env, exception, to_string);

        if (string) {
            const char *utf = (*env)->GetStringUTFChars(env, string, NULL);

            if (utf) {
                snprintf(text, sizeof text, "%s", utf);
                (*env)->ReleaseStringUTFChars(env, string, utf);
            }
        }

        (*env)->ExceptionClear(env);
    }

    set_error(error_out, text);
}

static JNIEnv *attach(ajvm *vm, char **error_out) {
    if (in_callback) {
        set_error(error_out, "ajvm_* must not be called from a callback thread");
        return NULL;
    }

    JNIEnv *env = NULL;
    jint status = (*vm->java_vm)->GetEnv(vm->java_vm, (void **)&env, JNI_VERSION_1_8);

    if (status == JNI_EDETACHED) {
        status = (*vm->java_vm)->AttachCurrentThread(vm->java_vm, (void **)&env, NULL);
    }

    if (status != JNI_OK) {
        set_error(error_out, "cannot attach the calling thread to the vm");
        return NULL;
    }

    return env;
}

static jbyteArray make_array(JNIEnv *env, const uint8_t *bytes, size_t length) {
    jbyteArray array = (*env)->NewByteArray(env, (jsize)length);

    if (array && length) {
        (*env)->SetByteArrayRegion(env, array, 0, (jsize)length, (const jbyte *)bytes);
    }

    return array;
}

ajvm *ajvm_create(const char *java_home, const char *class_path, const char *properties,
                  ajvm_callbacks given, char **error_out) {
    pthread_mutex_lock(&call_lock);

    if (created) {
        pthread_mutex_unlock(&call_lock);
        set_error(error_out, "only one VM per process");
        return NULL;
    }

    created = 1;
    pthread_mutex_unlock(&call_lock);
    callbacks = given;
    properties = properties ? properties : "";
    const char *data = property_value(properties, "dataDir");
    char data_dir[2048], cache_dir[2048], tmp_dir[2048];
    snprintf(data_dir, sizeof data_dir, "%s", data ? data : "");
    const char *cache = property_value(properties, "cacheDir");
    snprintf(cache_dir, sizeof cache_dir, "%s", cache ? cache : "");
    const char *tmp = property_value(properties, "tmpDir");
    snprintf(tmp_dir, sizeof tmp_dir, "%s", tmp ? tmp : "");

    create_vm_fn create = find_create_vm(java_home);

    if (!create) {
        set_error(error_out, "JNI_CreateJavaVM was not found");
        return NULL;
    }

    options_list list = {{0}, 0};
    char buffer[4096];
    snprintf(buffer, sizeof buffer, "-Djava.home=%s", java_home);
    add_option(&list, buffer);
    snprintf(buffer, sizeof buffer, "-Djava.class.path=%s", class_path);
    add_option(&list, buffer);
    add_option(&list, "-Xmx512m");

    if (tmp_dir[0]) {
        snprintf(buffer, sizeof buffer, "-Djava.io.tmpdir=%s", tmp_dir);
        add_option(&list, buffer);
    }

    if (data_dir[0]) {
        snprintf(buffer, sizeof buffer, "-Duser.home=%s", data_dir);
        add_option(&list, buffer);
    }

    read_options_file(&list, java_home, data_dir, cache_dir, tmp_dir);

    const char *line = properties;

    while (*line) {
        const char *end = strchr(line, '\n');
        size_t length = end ? (size_t)(end - line) : strlen(line);
        int reserved = (length > 8 && strncmp(line, "dataDir=", 8) == 0)
            || (length > 9 && strncmp(line, "cacheDir=", 9) == 0)
            || (length > 7 && strncmp(line, "tmpDir=", 7) == 0);

        if (!reserved && memchr(line, '=', length)) {
            snprintf(buffer, sizeof buffer, "-D%.*s", (int)length, line);
            add_option(&list, buffer);
        }

        line = end ? end + 1 : line + length;
    }

    JavaVMOption *options = calloc((size_t)list.count, sizeof(JavaVMOption));

    for (int i = 0; i < list.count; i++) {
        options[i].optionString = list.items[i];
    }

    JavaVMInitArgs args = {.version = JNI_VERSION_1_8, .nOptions = list.count, .options = options,
                           .ignoreUnrecognized = JNI_TRUE};
    JavaVM *java_vm = NULL;
    JNIEnv *env = NULL;
    jint status = create(&java_vm, (void **)&env, &args);
    free(options);

    for (int i = 0; i < list.count; i++) {
        free(list.items[i]);
    }

    if (status != JNI_OK) {
        char code[32];
        snprintf(code, sizeof code, "%d", (int)status);
        set_error_format(error_out, "JNI_CreateJavaVM failed with code %s", code);
        return NULL;
    }

    ajvm *vm = calloc(1, sizeof *vm);
    vm->java_vm = java_vm;
    jclass bridge = (*env)->FindClass(env, BRIDGE);

    if (!bridge) {
        describe_exception(env, error_out);
        free(vm);
        return NULL;
    }

    vm->bridge = (jclass)(*env)->NewGlobalRef(env, bridge);
    JNINativeMethod natives[] = {
        {"complete", "(J[B)V", (void *)native_complete},
        {"emit", "([B)V", (void *)native_emit},
        {"fetch", "(J[B[B)V", (void *)native_fetch},
        {"fetchCancel", "(J)V", (void *)native_fetch_cancel},
    };

    if ((*env)->RegisterNatives(env, vm->bridge, natives, 4) != JNI_OK) {
        describe_exception(env, error_out);
        free(vm);
        return NULL;
    }

    vm->start = (*env)->GetStaticMethodID(env, vm->bridge, "start", "([B)Ljava/lang/String;");
    vm->call = (*env)->GetStaticMethodID(env, vm->bridge, "call", "(J[B)V");
    vm->fetch_result = (*env)->GetStaticMethodID(env, vm->bridge, "fetchResult", "(J[B[B)V");

    if (!vm->start || !vm->call || !vm->fetch_result) {
        describe_exception(env, error_out);
        free(vm);
        return NULL;
    }

    return vm;
}

static int locked_start(ajvm *vm, const uint8_t *config, size_t length, char **error_out) {
    JNIEnv *env = attach(vm, error_out);

    if (!env) {
        return 1;
    }

    jbyteArray array = make_array(env, config, length);
    jstring result = (jstring)(*env)->CallStaticObjectMethod(env, vm->bridge, vm->start, array);

    if ((*env)->ExceptionCheck(env)) {
        describe_exception(env, error_out);
        return 1;
    }

    if (!result) {
        return 0;
    }

    const char *utf = (*env)->GetStringUTFChars(env, result, NULL);
    set_error(error_out, utf ? utf : "start failed");

    if (utf) {
        (*env)->ReleaseStringUTFChars(env, result, utf);
    }

    return 1;
}

static int locked_call(ajvm *vm, int64_t request_id, const uint8_t *request, size_t length, char **error_out) {
    JNIEnv *env = attach(vm, error_out);

    if (!env) {
        return 1;
    }

    jbyteArray array = make_array(env, request, length);
    (*env)->CallStaticVoidMethod(env, vm->bridge, vm->call, (jlong)request_id, array);

    if ((*env)->ExceptionCheck(env)) {
        describe_exception(env, error_out);
        return 1;
    }

    return 0;
}

static int locked_fetch_result(ajvm *vm, int64_t id, const uint8_t *meta, size_t meta_length,
                               const uint8_t *body, size_t body_length, char **error_out) {
    JNIEnv *env = attach(vm, error_out);

    if (!env) {
        return 1;
    }

    jbyteArray meta_array = make_array(env, meta, meta_length);
    jbyteArray body_array = body ? make_array(env, body, body_length) : NULL;
    (*env)->CallStaticVoidMethod(env, vm->bridge, vm->fetch_result, (jlong)id, meta_array, body_array);

    if ((*env)->ExceptionCheck(env)) {
        describe_exception(env, error_out);
        return 1;
    }

    return 0;
}

int ajvm_start(ajvm *vm, const uint8_t *config, size_t length, char **error_out) {
    pthread_mutex_lock(&call_lock);
    int status = locked_start(vm, config, length, error_out);
    pthread_mutex_unlock(&call_lock);

    return status;
}

int ajvm_call(ajvm *vm, int64_t request_id, const uint8_t *request, size_t length, char **error_out) {
    pthread_mutex_lock(&call_lock);
    int status = locked_call(vm, request_id, request, length, error_out);
    pthread_mutex_unlock(&call_lock);

    return status;
}

int ajvm_fetch_result(ajvm *vm, int64_t id, const uint8_t *meta, size_t meta_length,
                      const uint8_t *body, size_t body_length, char **error_out) {
    pthread_mutex_lock(&call_lock);
    int status = locked_fetch_result(vm, id, meta, meta_length, body, body_length, error_out);
    pthread_mutex_unlock(&call_lock);

    return status;
}

void ajvm_free_string(char *string) {
    free(string);
}

void ajvm_destroy(ajvm *vm) {
    if (vm) {
        (*vm->java_vm)->DestroyJavaVM(vm->java_vm);
        free(vm);
    }
}
