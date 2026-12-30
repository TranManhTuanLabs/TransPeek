// Purpose: in-process VieNeu Nano inference through bundled native engines.
#include "VieNeuNative.h"

#include <dlfcn.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// Purpose: ORT header fetched by the pinned vendor script before compiling.
#include "onnxruntime_c_api.h"

// Purpose: sea-g2p C ABI function shapes, loaded from the bundled dylib.
typedef void *(*SeaOpenFn)(const char *);
typedef char *(*SeaPhonemizeFn)(const void *, const char *, int);
typedef void (*SeaFreeFn)(char *);
typedef void (*SeaCloseFn)(void *);
typedef const char *(*SeaErrorFn)(void);

// Purpose: loaded sessions, libraries and cached unconditional context.
struct TPVieNeuEngine {
    void *ort_library;
    void *sea_library;
    const OrtApi *api;
    OrtEnv *env;
    OrtSessionOptions *options;
    OrtMemoryInfo *memory;
    OrtSession *text;
    OrtSession *duration;
    OrtSession *vector;
    OrtSession *decoder;
    void *sea_handle;
    SeaPhonemizeFn sea_phonemize;
    SeaFreeFn sea_free;
    SeaCloseFn sea_close;
    SeaErrorFn sea_error;
    float *null_context;
    int64_t *null_dims;
    size_t null_dim_count;
    size_t null_count;
};

// Purpose: copy one failure message into the caller's buffer.
static void set_error(char *error, int error_len, const char *message) {
    if (error && error_len > 0) snprintf(error, (size_t)error_len, "%s", message ? message : "unknown error");
}

// Purpose: consume an OrtStatus, copying its message on failure.
static int check_status(TPVieNeuEngine *engine, OrtStatus *status, char *error, int error_len) {
    if (!status) return 1;
    set_error(error, error_len, engine->api->GetErrorMessage(status));
    engine->api->ReleaseStatus(status);
    return 0;
}

// Purpose: join a model directory and file name into malloc'd storage.
static char *join_path(const char *dir, const char *name) {
    size_t length = strlen(dir) + strlen(name) + 2;
    char *path = malloc(length);
    if (path) snprintf(path, length, "%s/%s", dir, name);
    return path;
}

// Purpose: create one tensor view over caller-owned data.
static OrtValue *make_tensor(TPVieNeuEngine *engine, void *data, size_t bytes,
                             const int64_t *shape, size_t shape_len,
                             ONNXTensorElementDataType type,
                             char *error, int error_len) {
    OrtValue *value = NULL;
    OrtStatus *status = engine->api->CreateTensorWithDataAsOrtValue(
        engine->memory, data, bytes, shape, shape_len, type, &value);
    return check_status(engine, status, error, error_len) ? value : NULL;
}

// Purpose: run one graph and copy its first float output plus dimensions.
static int run_graph(TPVieNeuEngine *engine, OrtSession *session,
                     const char *const *names, OrtValue **inputs, size_t input_count,
                     float **out, size_t *out_count,
                     int64_t **out_dims, size_t *out_dim_count,
                     char *error, int error_len) {
    const char *output_names[] = {"output"};
    OrtValue *output = NULL;
    // Purpose: output name is graph-specific; query it instead of guessing.
    size_t output_count = 0;
    if (!check_status(engine, engine->api->SessionGetOutputCount(session, &output_count), error, error_len)) return 0;
    if (output_count == 0) { set_error(error, error_len, "ONNX graph has no output"); return 0; }
    char *output_name = NULL;
    OrtAllocator *allocator = NULL;
    if (!check_status(engine, engine->api->GetAllocatorWithDefaultOptions(&allocator), error, error_len)) return 0;
    if (!check_status(engine, engine->api->SessionGetOutputName(session, 0, allocator, &output_name), error, error_len)) return 0;
    output_names[0] = output_name;
    OrtStatus *status = engine->api->Run(session, NULL, names, (const OrtValue *const *)inputs,
                                         input_count, output_names, 1, &output);
    allocator->Free(allocator, output_name);
    if (!check_status(engine, status, error, error_len)) return 0;

    OrtTensorTypeAndShapeInfo *info = NULL;
    int ok = check_status(engine, engine->api->GetTensorTypeAndShape(output, &info), error, error_len);
    size_t count = 0;
    if (ok) ok = check_status(engine, engine->api->GetTensorShapeElementCount(info, &count), error, error_len);
    size_t dim_count = 0;
    if (ok) ok = check_status(engine, engine->api->GetDimensionsCount(info, &dim_count), error, error_len);
    int64_t *dims = dim_count ? malloc(dim_count * sizeof(int64_t)) : NULL;
    if (ok && dim_count && !dims) { set_error(error, error_len, "out of memory"); ok = 0; }
    if (ok && dim_count) ok = check_status(engine, engine->api->GetDimensions(info, dims, dim_count), error, error_len);
    // Purpose: refuse non-float outputs instead of reading them as float.
    ONNXTensorElementDataType element_type = ONNX_TENSOR_ELEMENT_DATA_TYPE_UNDEFINED;
    if (ok) ok = check_status(engine, engine->api->GetTensorElementType(info, &element_type), error, error_len);
    if (ok && element_type != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) {
        set_error(error, error_len, "ONNX graph output is not float"); ok = 0;
    }
    float *data = NULL;
    if (ok) ok = check_status(engine, engine->api->GetTensorMutableData(output, (void **)&data), error, error_len);
    if (ok && count && !data) { set_error(error, error_len, "ONNX graph output has no data"); ok = 0; }
    float *copy = ok && count ? malloc(count * sizeof(float)) : NULL;
    if (ok && count && !copy) { set_error(error, error_len, "out of memory"); ok = 0; }
    if (ok && count) memcpy(copy, data, count * sizeof(float));
    if (info) engine->api->ReleaseTensorTypeAndShapeInfo(info);
    engine->api->ReleaseValue(output);
    if (!ok) { free(copy); free(dims); return 0; }
    *out = copy;
    *out_count = count;
    if (out_dims) *out_dims = dims; else free(dims);
    if (out_dim_count) *out_dim_count = dim_count;
    return 1;
}

// Purpose: release input tensor views after a graph run.
static void release_values(TPVieNeuEngine *engine, OrtValue **values, size_t count) {
    for (size_t i = 0; i < count; i++) if (values[i]) engine->api->ReleaseValue(values[i]);
}

// Purpose: open one pinned Nano graph from the model directory.
static OrtSession *open_session(TPVieNeuEngine *engine, const char *dir, const char *name,
                                char *error, int error_len) {
    char *path = join_path(dir, name);
    OrtSession *session = NULL;
    OrtStatus *status = path ? engine->api->CreateSession(engine->env, path, engine->options, &session) : NULL;
    free(path);
    if (!path) { set_error(error, error_len, "out of memory"); return NULL; }
    return check_status(engine, status, error, error_len) ? session : NULL;
}

// Purpose: load bundled engines and all four Nano graphs once.
TPVieNeuEngine *tp_vieneu_create(const char *ort_dylib, const char *sea_dylib,
                                 const char *model_dir, char *error, int error_len) {
    TPVieNeuEngine *engine = calloc(1, sizeof(*engine));
    if (!engine) { set_error(error, error_len, "out of memory"); return NULL; }
    engine->ort_library = dlopen(ort_dylib, RTLD_NOW | RTLD_LOCAL);
    if (!engine->ort_library) { set_error(error, error_len, dlerror()); tp_vieneu_destroy(engine); return NULL; }
    typedef const OrtApiBase *(*GetApiBaseFn)(void);
    GetApiBaseFn get_api_base = (GetApiBaseFn)dlsym(engine->ort_library, "OrtGetApiBase");
    if (!get_api_base) { set_error(error, error_len, "OrtGetApiBase missing"); tp_vieneu_destroy(engine); return NULL; }
    engine->api = get_api_base()->GetApi(ORT_API_VERSION);
    if (!engine->api) { set_error(error, error_len, "ONNX Runtime API version mismatch"); tp_vieneu_destroy(engine); return NULL; }

    if (!check_status(engine, engine->api->CreateEnv(ORT_LOGGING_LEVEL_WARNING, "TransPeek", &engine->env), error, error_len) ||
        !check_status(engine, engine->api->CreateSessionOptions(&engine->options), error, error_len) ||
        !check_status(engine, engine->api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &engine->memory), error, error_len)) {
        tp_vieneu_destroy(engine); return NULL;
    }
    // Purpose: cap threads so synthesis never saturates the whole Mac.
    long cores = sysconf(_SC_NPROCESSORS_ONLN);
    int threads = cores > 8 ? 4 : cores > 2 ? (int)(cores / 2) : 1;
    // Purpose: check_status tolerates NULL status; ReleaseStatus may not.
    check_status(engine, engine->api->SetIntraOpNumThreads(engine->options, threads), error, error_len);
    check_status(engine, engine->api->SetInterOpNumThreads(engine->options, 1), error, error_len);
    check_status(engine, engine->api->SetSessionGraphOptimizationLevel(engine->options, ORT_ENABLE_ALL), error, error_len);

    engine->text = open_session(engine, model_dir, "text_encoder.onnx", error, error_len);
    engine->duration = engine->text ? open_session(engine, model_dir, "duration_predictor.onnx", error, error_len) : NULL;
    engine->vector = engine->duration ? open_session(engine, model_dir, "vector_estimator.onnx", error, error_len) : NULL;
    engine->decoder = engine->vector ? open_session(engine, model_dir, "codec_decoder.onnx", error, error_len) : NULL;
    if (!engine->decoder) { tp_vieneu_destroy(engine); return NULL; }

    engine->sea_library = dlopen(sea_dylib, RTLD_NOW | RTLD_LOCAL);
    if (!engine->sea_library) { set_error(error, error_len, dlerror()); tp_vieneu_destroy(engine); return NULL; }
    SeaOpenFn sea_open = (SeaOpenFn)dlsym(engine->sea_library, "sea_g2p_open");
    engine->sea_phonemize = (SeaPhonemizeFn)dlsym(engine->sea_library, "sea_g2p_phonemize");
    engine->sea_free = (SeaFreeFn)dlsym(engine->sea_library, "sea_g2p_string_free");
    engine->sea_close = (SeaCloseFn)dlsym(engine->sea_library, "sea_g2p_close");
    engine->sea_error = (SeaErrorFn)dlsym(engine->sea_library, "sea_g2p_last_error");
    char *dict = join_path(model_dir, "sea_g2p.bin");
    engine->sea_handle = sea_open && dict ? sea_open(dict) : NULL;
    free(dict);
    if (!engine->sea_handle || !engine->sea_phonemize || !engine->sea_free) {
        set_error(error, error_len, engine->sea_error ? engine->sea_error() : "sea-g2p failed to open");
        tp_vieneu_destroy(engine); return NULL;
    }
    return engine;
}

// Purpose: release sessions before unloading their libraries.
void tp_vieneu_destroy(TPVieNeuEngine *engine) {
    if (!engine) return;
    if (engine->api) {
        if (engine->text) engine->api->ReleaseSession(engine->text);
        if (engine->duration) engine->api->ReleaseSession(engine->duration);
        if (engine->vector) engine->api->ReleaseSession(engine->vector);
        if (engine->decoder) engine->api->ReleaseSession(engine->decoder);
        if (engine->memory) engine->api->ReleaseMemoryInfo(engine->memory);
        if (engine->options) engine->api->ReleaseSessionOptions(engine->options);
        if (engine->env) engine->api->ReleaseEnv(engine->env);
    }
    if (engine->sea_handle && engine->sea_close) engine->sea_close(engine->sea_handle);
    free(engine->null_context);
    free(engine->null_dims);
    if (engine->sea_library) dlclose(engine->sea_library);
    if (engine->ort_library) dlclose(engine->ort_library);
    free(engine);
}

// Purpose: phonemize with punctuation normalisation, matching Windows.
char *tp_vieneu_phonemize(TPVieNeuEngine *engine, const char *text,
                          char *error, int error_len) {
    // Purpose: never dereference a torn-down engine.
    if (!engine || !engine->sea_phonemize || !engine->sea_handle || !text) {
        set_error(error, error_len, "VieNeu engine is not loaded");
        return NULL;
    }
    char *result = engine->sea_phonemize(engine->sea_handle, text, 1);
    if (!result) {
        set_error(error, error_len, engine->sea_error ? engine->sea_error() : "sea-g2p phonemize failed");
        return NULL;
    }
    char *copy = strdup(result);
    engine->sea_free(result);
    if (!copy) set_error(error, error_len, "out of memory");
    return copy;
}

// Purpose: deterministic Box-Muller noise, matching the Windows adapter.
static void fill_noise(float *x, size_t count) {
    uint64_t state = 1234;
    for (size_t i = 0; i < count; i += 2) {
        // Purpose: small LCG replaces .NET Random; exact noise need not match.
        state = state * 6364136223846793005ULL + 1442695040888963407ULL;
        double u1 = 1.0 - ((state >> 11) * (1.0 / 9007199254740992.0));
        state = state * 6364136223846793005ULL + 1442695040888963407ULL;
        double u2 = (state >> 11) * (1.0 / 9007199254740992.0);
        double magnitude = sqrt(-2.0 * log(u1));
        x[i] = (float)(magnitude * cos(2.0 * M_PI * u2));
        if (i + 1 < count) x[i + 1] = (float)(magnitude * sin(2.0 * M_PI * u2));
    }
}

// Purpose: run text_encoder for one id sequence and style.
static int run_text(TPVieNeuEngine *engine, const int64_t *ids, int ids_len,
                    const float *style, int style_len,
                    float **out, size_t *out_count, int64_t **dims, size_t *dim_count,
                    char *error, int error_len) {
    int64_t ids_shape[] = {1, ids_len};
    int64_t style_shape[] = {1, 50, 256};
    if (style_len != 50 * 256) { set_error(error, error_len, "VieNeu style must contain 12800 values"); return 0; }
    OrtValue *inputs[2] = {
        make_tensor(engine, (void *)ids, (size_t)ids_len * sizeof(int64_t), ids_shape, 2,
                    ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, error, error_len),
        NULL,
    };
    if (inputs[0]) inputs[1] = make_tensor(engine, (void *)style, (size_t)style_len * sizeof(float),
                                           style_shape, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    const char *names[] = {"ids", "style"};
    int ok = inputs[0] && inputs[1] &&
        run_graph(engine, engine->text, names, inputs, 2, out, out_count, dims, dim_count, error, error_len);
    release_values(engine, inputs, 2);
    return ok;
}

// Purpose: run vector_estimator for one Euler/CFG branch.
static int run_velocity(TPVieNeuEngine *engine, float *x, int frames, float t,
                        float *context, size_t context_count, const int64_t *context_dims, size_t context_dim_count,
                        unsigned char *mask, int mask_len,
                        const float *speaker, int speaker_len,
                        const float *style, int style_len,
                        float **out, size_t *out_count, char *error, int error_len) {
    int64_t x_shape[] = {1, 144, frames};
    int64_t t_shape[] = {1};
    int64_t mask_shape[] = {1, mask_len};
    int64_t speaker_shape[] = {1, speaker_len};
    int64_t style_shape[] = {1, 50, 256};
    OrtValue *inputs[6] = {NULL, NULL, NULL, NULL, NULL, NULL};
    inputs[0] = make_tensor(engine, x, (size_t)144 * frames * sizeof(float), x_shape, 3,
                            ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    if (inputs[0]) inputs[1] = make_tensor(engine, &t, sizeof(float), t_shape, 1,
                                           ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    if (inputs[1]) inputs[2] = make_tensor(engine, context, context_count * sizeof(float),
                                           context_dims, context_dim_count,
                                           ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    if (inputs[2]) inputs[3] = make_tensor(engine, mask, (size_t)mask_len, mask_shape, 2,
                                           ONNX_TENSOR_ELEMENT_DATA_TYPE_BOOL, error, error_len);
    if (inputs[3]) inputs[4] = make_tensor(engine, (void *)speaker, (size_t)speaker_len * sizeof(float),
                                           speaker_shape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    if (inputs[4]) inputs[5] = make_tensor(engine, (void *)style, (size_t)style_len * sizeof(float),
                                           style_shape, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    const char *names[] = {"x", "t", "ctx", "ctx_mask", "spk", "style"};
    int ok = inputs[5] && run_graph(engine, engine->vector, names, inputs, 6,
                                    out, out_count, NULL, NULL, error, error_len);
    release_values(engine, inputs, 6);
    return ok;
}

// Purpose: full Nano chunk inference: context, duration, flow, decoder.
int tp_vieneu_infer(TPVieNeuEngine *engine, const int64_t *ids, int ids_len,
                    int64_t bos_id, int64_t eos_id, int64_t pad_id,
                    const float *speaker, int speaker_len,
                    const float *style, int style_len,
                    const float *null_speaker, int null_speaker_len,
                    const float *null_style, int null_style_len,
                    double flow_fps, float **out_samples, int *out_count,
                    char *error, int error_len) {
    *out_samples = NULL;
    *out_count = 0;
    // Purpose: validate every caller buffer before native inference.
    if (!engine || !engine->text || !engine->duration || !engine->vector || !engine->decoder ||
        !ids || ids_len <= 0 || !speaker || speaker_len <= 0 ||
        !style || style_len != 50 * 256 || !null_speaker || null_speaker_len <= 0 ||
        !null_style || null_style_len != 50 * 256 ||
        !isfinite(flow_fps) || flow_fps <= 0) {
        set_error(error, error_len, "VieNeu inference inputs are invalid");
        return 0;
    }
    if (!engine->null_context) {
        int64_t null_ids[] = {bos_id, eos_id};
        if (!run_text(engine, null_ids, 2, null_style, null_style_len,
                      &engine->null_context, &engine->null_count,
                      &engine->null_dims, &engine->null_dim_count, error, error_len)) return 0;
    }
    float *context = NULL; size_t context_count = 0;
    int64_t *context_dims = NULL; size_t context_dim_count = 0;
    if (!run_text(engine, ids, ids_len, style, style_len,
                  &context, &context_count, &context_dims, &context_dim_count, error, error_len)) return 0;

    unsigned char *mask = malloc((size_t)ids_len);
    if (!mask) { free(context); free(context_dims); set_error(error, error_len, "out of memory"); return 0; }
    for (int i = 0; i < ids_len; i++) mask[i] = ids[i] != pad_id;

    int64_t mask_shape[] = {1, ids_len};
    int64_t speaker_shape[] = {1, speaker_len};
    OrtValue *duration_inputs[3] = {NULL, NULL, NULL};
    duration_inputs[0] = make_tensor(engine, context, context_count * sizeof(float),
                                     context_dims, context_dim_count,
                                     ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    if (duration_inputs[0]) duration_inputs[1] = make_tensor(engine, mask, (size_t)ids_len, mask_shape, 2,
                                                             ONNX_TENSOR_ELEMENT_DATA_TYPE_BOOL, error, error_len);
    if (duration_inputs[1]) duration_inputs[2] = make_tensor(engine, (void *)speaker,
                                                             (size_t)speaker_len * sizeof(float), speaker_shape, 2,
                                                             ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len);
    const char *duration_names[] = {"ctx", "ctx_mask", "spk"};
    float *duration = NULL; size_t duration_count = 0;
    int ok = duration_inputs[2] && run_graph(engine, engine->duration, duration_names, duration_inputs, 3,
                                             &duration, &duration_count, NULL, NULL, error, error_len);
    release_values(engine, duration_inputs, 3);
    if (!ok || duration_count == 0) {
        free(duration); free(mask); free(context); free(context_dims);
        if (ok) set_error(error, error_len, "duration predictor returned no value");
        return 0;
    }
    double seconds = exp((double)duration[0]);
    free(duration);
    // Purpose: NaN/inf duration must not reach the frames cast.
    if (!isfinite(seconds) || seconds <= 0) seconds = 1.0;
    if (seconds > 15.0) seconds = 15.0;
    int frames = (int)lround(seconds * flow_fps);
    if (frames < 2) frames = 2;
    size_t x_count = (size_t)144 * (size_t)frames;
    float *x = malloc(x_count * sizeof(float));
    if (!x) { free(mask); free(context); free(context_dims); set_error(error, error_len, "out of memory"); return 0; }
    fill_noise(x, x_count);

    unsigned char null_mask[] = {1, 1};
    const int steps = 16;
    const float cfg_scale = 3.0f;
    for (int step = 0; step < steps && ok; step++) {
        float t = (float)step / (float)steps;
        float *velocity = NULL; size_t velocity_count = 0;
        float *null_velocity = NULL; size_t null_velocity_count = 0;
        ok = run_velocity(engine, x, frames, t, context, context_count, context_dims, context_dim_count,
                          mask, ids_len, speaker, speaker_len, style, style_len,
                          &velocity, &velocity_count, error, error_len);
        if (ok) ok = run_velocity(engine, x, frames, t, engine->null_context, engine->null_count,
                                  engine->null_dims, engine->null_dim_count,
                                  null_mask, 2, null_speaker, null_speaker_len,
                                  null_style, null_style_len,
                                  &null_velocity, &null_velocity_count, error, error_len);
        if (ok && (velocity_count != x_count || null_velocity_count != x_count)) {
            set_error(error, error_len, "vector estimator returned an unexpected shape");
            ok = 0;
        }
        if (ok) {
            for (size_t i = 0; i < x_count; i++)
                x[i] += (1.0f / steps) * (null_velocity[i] + cfg_scale * (velocity[i] - null_velocity[i]));
        }
        free(velocity);
        free(null_velocity);
    }
    free(mask); free(context); free(context_dims);
    if (!ok) { free(x); return 0; }

    int64_t x_shape[] = {1, 144, frames};
    OrtValue *decoder_inputs[1] = {
        make_tensor(engine, x, x_count * sizeof(float), x_shape, 3,
                    ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, error, error_len)
    };
    const char *decoder_names[] = {"x"};
    float *samples = NULL; size_t sample_count = 0;
    ok = decoder_inputs[0] && run_graph(engine, engine->decoder, decoder_names, decoder_inputs, 1,
                                        &samples, &sample_count, NULL, NULL, error, error_len);
    release_values(engine, decoder_inputs, 1);
    free(x);
    if (!ok) return 0;
    for (size_t i = 0; i < sample_count; i++) {
        if (samples[i] > 1.0f) samples[i] = 1.0f;
        if (samples[i] < -1.0f) samples[i] = -1.0f;
    }
    *out_samples = samples;
    *out_count = (int)sample_count;
    return 1;
}

// Purpose: free bridge allocations from Swift.
void tp_vieneu_free(void *pointer) { free(pointer); }

// Purpose: zlib inflate for deflated NPZ entries.
#include <zlib.h>

// Purpose: read a little-endian uint16 from zip bytes.
static unsigned read_u16(const unsigned char *p) { return p[0] | (p[1] << 8); }
// Purpose: read a little-endian uint32 from zip bytes.
static unsigned read_u32(const unsigned char *p) {
    return p[0] | (p[1] << 8) | (p[2] << 16) | ((unsigned)p[3] << 24);
}
// Purpose: read a little-endian uint64 from ZIP64 extra bytes.
static uint64_t read_u64(const unsigned char *p) {
    uint64_t value = 0;
    for (int i = 7; i >= 0; i--) value = (value << 8) | p[i];
    return value;
}

// Purpose: extract one float32 .npy entry from constants.npz.
int tp_vieneu_read_npz_floats(const char *path, const char *entry,
                              float **out_values, int *out_count,
                              char *error, int error_len) {
    if (!path || !entry || !out_values || !out_count) {
        set_error(error, error_len, "constants.npz arguments invalid"); return 0;
    }
    *out_values = NULL;
    *out_count = 0;
    FILE *file = fopen(path, "rb");
    if (!file) { set_error(error, error_len, "constants.npz could not be opened"); return 0; }
    if (fseek(file, 0, SEEK_END) != 0) {
        fclose(file); set_error(error, error_len, "constants.npz could not be read"); return 0;
    }
    long file_size_long = ftell(file);
    if (file_size_long <= 0) { fclose(file); set_error(error, error_len, "constants.npz is empty"); return 0; }
    size_t file_size = (size_t)file_size_long;
    if (fseek(file, 0, SEEK_SET) != 0) {
        fclose(file); set_error(error, error_len, "constants.npz could not be read"); return 0;
    }
    unsigned char *zip = malloc(file_size);
    if (!zip || fread(zip, 1, file_size, file) != file_size) {
        fclose(file); free(zip); set_error(error, error_len, "constants.npz could not be read"); return 0;
    }
    fclose(file);

    unsigned char *raw = NULL;
    size_t raw_size = 0;
    size_t entry_len = strlen(entry);
    for (size_t offset = 0; offset + 30 <= file_size;) {
        if (read_u32(zip + offset) != 0x04034b50) break;
        unsigned method = read_u16(zip + offset + 8);
        uint64_t compressed_size = read_u32(zip + offset + 18);
        uint64_t uncompressed_size = read_u32(zip + offset + 22);
        size_t name_len = read_u16(zip + offset + 26);
        size_t extra_len = read_u16(zip + offset + 28);
        size_t name_offset = offset + 30;
        // Purpose: name and extra fields must stay inside the file.
        if (name_len > file_size - name_offset ||
            extra_len > file_size - name_offset - name_len) break;
        size_t extra_offset = name_offset + name_len;
        size_t data_offset = extra_offset + extra_len;
        // Purpose: ZIP64 stores real sizes in extra field 0x0001 when the
        // local header carries 0xFFFFFFFF; constants.npz uses this form,
        // and treating the sentinel as a size caused the #548 crash.
        if (uncompressed_size == 0xFFFFFFFFu || compressed_size == 0xFFFFFFFFu) {
            size_t cursor = extra_offset;
            size_t extra_end = extra_offset + extra_len;
            int found_zip64 = 0;
            while (cursor + 4 <= extra_end) {
                unsigned tag = read_u16(zip + cursor);
                size_t field_len = read_u16(zip + cursor + 2);
                cursor += 4;
                if (field_len > extra_end - cursor) break;
                if (tag == 0x0001) {
                    size_t field_cursor = cursor;
                    size_t field_end = cursor + field_len;
                    if (uncompressed_size == 0xFFFFFFFFu) {
                        if (field_end - field_cursor < 8) break;
                        uncompressed_size = read_u64(zip + field_cursor);
                        field_cursor += 8;
                    }
                    if (compressed_size == 0xFFFFFFFFu) {
                        if (field_end - field_cursor < 8) break;
                        compressed_size = read_u64(zip + field_cursor);
                    }
                    found_zip64 = 1;
                    break;
                }
                cursor += field_len;
            }
            if (!found_zip64) break;
        }
        // Purpose: every entry payload must fit in the file, and constants
        // entries are small; anything else is a corrupt archive.
        if (compressed_size > file_size - data_offset ||
            uncompressed_size > 64u * 1024u * 1024u) break;
        if (entry_len == name_len && memcmp(zip + name_offset, entry, name_len) == 0) {
            raw_size = (size_t)uncompressed_size;
            raw = malloc(raw_size ? raw_size : 1);
            if (!raw) break;
            if (method == 0) {
                // Purpose: stored entries copy exactly the bytes present.
                if (compressed_size != uncompressed_size) { free(raw); raw = NULL; break; }
                memcpy(raw, zip + data_offset, raw_size);
            } else if (method == 8) {
                z_stream stream = {0};
                stream.next_in = zip + data_offset;
                stream.avail_in = (uInt)compressed_size;
                stream.next_out = raw;
                stream.avail_out = (uInt)raw_size;
                if (inflateInit2(&stream, -MAX_WBITS) != Z_OK ||
                    inflate(&stream, Z_FINISH) != Z_STREAM_END ||
                    stream.total_out != raw_size) {
                    inflateEnd(&stream);
                    free(raw); raw = NULL;
                } else {
                    inflateEnd(&stream);
                }
            } else {
                free(raw); raw = NULL;
            }
            break;
        }
        offset = data_offset + (size_t)compressed_size;
    }
    free(zip);
    if (!raw || raw_size < 10) {
        free(raw); set_error(error, error_len, "constants.npz entry missing"); return 0;
    }
    // Purpose: validate the .npy magic before trusting its header length.
    if (memcmp(raw, "\x93NUMPY", 6) != 0) {
        free(raw); set_error(error, error_len, "constants.npz entry invalid"); return 0;
    }
    // Purpose: .npy v1 header is 10 bytes plus a uint16 header length;
    // v2/v3 use a uint32 length after the same 8-byte prefix.
    size_t header;
    if (raw[6] == 1) {
        header = 10 + read_u16(raw + 8);
    } else if ((raw[6] == 2 || raw[6] == 3) && raw_size >= 12) {
        header = 12 + read_u32(raw + 8);
    } else {
        free(raw); set_error(error, error_len, "constants.npz header invalid"); return 0;
    }
    if (header >= raw_size || (raw_size - header) % sizeof(float) != 0) {
        free(raw); set_error(error, error_len, "constants.npz header invalid"); return 0;
    }
    size_t count = (raw_size - header) / sizeof(float);
    if (count == 0 || count > 16u * 1024u * 1024u) {
        free(raw); set_error(error, error_len, "constants.npz entry invalid"); return 0;
    }
    float *values = malloc(count * sizeof(float));
    if (!values) { free(raw); set_error(error, error_len, "out of memory"); return 0; }
    memcpy(values, raw + header, count * sizeof(float));
    free(raw);
    *out_values = values;
    *out_count = (int)count;
    return 1;
}
