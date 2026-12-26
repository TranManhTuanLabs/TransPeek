// Purpose: small C bridge from Swift to the bundled VieNeu native engines.
#ifndef VIENEU_NATIVE_H
#define VIENEU_NATIVE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
// Purpose: opaque loaded VieNeu Nano engine.
typedef struct TPVieNeuEngine TPVieNeuEngine;
// Purpose: load ONNX Runtime, sea-g2p and the four Nano graphs.
TPVieNeuEngine *tp_vieneu_create(const char *ort_dylib, const char *sea_dylib,
                                 const char *model_dir, char *error, int error_len);
// Purpose: release every native resource owned by the engine.
void tp_vieneu_destroy(TPVieNeuEngine *engine);
// Purpose: phonemize UTF-8 text; caller frees with tp_vieneu_free.
char *tp_vieneu_phonemize(TPVieNeuEngine *engine, const char *text,
                          char *error, int error_len);
// Purpose: run one encoded chunk and return malloc'd 24 kHz float samples.
int tp_vieneu_infer(TPVieNeuEngine *engine, const int64_t *ids, int ids_len,
                    int64_t bos_id, int64_t eos_id, int64_t pad_id,
                    const float *speaker, int speaker_len,
                    const float *style, int style_len,
                    const float *null_speaker, int null_speaker_len,
                    const float *null_style, int null_style_len,
                    double flow_fps, float **out_samples, int *out_count,
                    char *error, int error_len);
// Purpose: read one float32 .npy entry from constants.npz.
int tp_vieneu_read_npz_floats(const char *path, const char *entry,
                              float **out_values, int *out_count,
                              char *error, int error_len);
// Purpose: free memory returned by this bridge.
void tp_vieneu_free(void *pointer);
#ifdef __cplusplus
}
#endif
#endif
