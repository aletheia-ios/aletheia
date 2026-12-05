#ifndef ALETHEIA_JVM_H
#define ALETHEIA_JVM_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Rules for callers.
 *
 * - One VM per process. A second ajvm_create fails with "only one VM per process", also after
 *   ajvm_destroy. Create the VM once and keep it for the life of the process.
 * - Calls into the VM (ajvm_start, ajvm_call, ajvm_fetch_result) are serialized internally, but
 *   must not be made from a callback thread: hop to another thread or queue first.
 * - ajvm_destroy must not run while any ajvm_* call is in flight, nor from a callback thread.
 * - Callbacks run on VM threads. Byte pointers passed to a callback are valid only for the duration
 *   of that callback: copy them. body is NULL (length 0) when Java passed null.
 * - error_out is overwritten without being freed: pass it in as NULL. On failure it holds a string
 *   to release with ajvm_free_string.
 */

typedef struct {
    void *context;
    void (*complete)(void *context, int64_t request_id, const uint8_t *bytes, size_t length);
    void (*emit)(void *context, const uint8_t *bytes, size_t length);
    void (*fetch)(void *context, int64_t id, const uint8_t *meta, size_t meta_length,
                  const uint8_t *body, size_t body_length);
    void (*fetch_cancel)(void *context, int64_t id);
} ajvm_callbacks;

typedef struct ajvm ajvm;

ajvm *ajvm_create(const char *java_home, const char *class_path, const char *properties,
                  ajvm_callbacks callbacks, char **error_out);
int ajvm_start(ajvm *vm, const uint8_t *config, size_t length, char **error_out);
int ajvm_call(ajvm *vm, int64_t request_id, const uint8_t *request, size_t length, char **error_out);
int ajvm_fetch_result(ajvm *vm, int64_t id, const uint8_t *meta, size_t meta_length,
                      const uint8_t *body, size_t body_length, char **error_out);
void ajvm_free_string(char *string);
void ajvm_destroy(ajvm *vm);

#ifdef __cplusplus
}
#endif

#endif
