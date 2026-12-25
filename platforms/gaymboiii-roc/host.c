/*
 * Freestanding wasm32 host bridge for the official GAYMBOIII Roc platform (wasm-canvas-v1).
 * Compiled once per platform release with:
 *   clang --target=wasm32 -O2 -nostdlib -c host.c -o targets/wasm32/host.wasm
 *
 * Zero OS/FS/network/Node capabilities: imports ONLY the pure canvas/audio
 * callbacks from the "gb" module provided by Go's wazero (or browser WebAssembly).
 */

#include <stddef.h>
#include <stdint.h>

/* ---- Host imports provided by wazero / browser ("gb" module) ---- */

__attribute__((import_module("gb"), import_name("draw_rect")))
extern void gb_draw_rect(float x, float y, float w, float h, uint32_t rgba);

__attribute__((import_module("gb"), import_name("draw_circle")))
extern void gb_draw_circle(float x, float y, float r, uint32_t rgba, int32_t filled);

__attribute__((import_module("gb"), import_name("draw_line")))
extern void gb_draw_line(float x1, float y1, float x2, float y2, float thickness, uint32_t rgba);

__attribute__((import_module("gb"), import_name("draw_text")))
extern void gb_draw_text(const uint8_t *ptr, uint32_t len, float x, float y, uint32_t rgba, int32_t align, int32_t scale);

__attribute__((import_module("gb"), import_name("draw_sprite")))
extern void gb_draw_sprite(const uint8_t *ptr, uint32_t len, float x, float y, int32_t anchor, int32_t flip, int32_t flash, float scale);

__attribute__((import_module("gb"), import_name("set_alpha")))
extern void gb_set_alpha(float alpha);

__attribute__((import_module("gb"), import_name("play_sfx")))
extern void gb_play_sfx(const uint8_t *ptr, uint32_t len);

__attribute__((import_module("gb"), import_name("set_music")))
extern void gb_set_music(const uint8_t *ptr, uint32_t len);

__attribute__((import_module("gb"), import_name("register_sprites_pb")))
extern void gb_register_sprites_pb(const uint8_t *ptr, uint32_t len);

__attribute__((import_module("gb"), import_name("register_audio_pb")))
extern void gb_register_audio_pb(const uint8_t *ptr, uint32_t len);

__attribute__((import_module("gb"), import_name("epoch_ms")))
extern int64_t gb_epoch_ms(void);

__attribute__((import_module("gb"), import_name("load_state")))
extern uint32_t gb_load_state(uint8_t *dst_ptr, uint32_t max_len);

__attribute__((import_module("gb"), import_name("save_state")))
extern void gb_save_state(const uint8_t *ptr, uint32_t len);

__attribute__((import_module("gb"), import_name("panic")))
extern void gb_panic(const uint8_t *ptr, uint32_t len);

__attribute__((import_module("gb"), import_name("dbg")))
extern void gb_dbg(const uint8_t *ptr, uint32_t len);

/* ---- Freestanding segregated free-list allocator for wasm32 ---- */

#define NUM_CLASSES 16
#define MIN_CLASS_SHIFT 4 /* 16 bytes minimum block */
#define WASM_PAGE_SIZE 65536u

typedef struct FreeNode {
    struct FreeNode *next;
} FreeNode;

typedef struct AllocHeader {
    uint32_t class_idx; /* < NUM_CLASSES for pooled, 0xFFFFFFFF for large */
    uint32_t size;      /* requested usable size */
    uint32_t base_off;  /* offset from block start to returned ptr */
    uint32_t _pad;
} AllocHeader; /* 16 bytes */

static FreeNode *g_free_lists[NUM_CLASSES];
static uint32_t g_heap_pos = 0;
static uint32_t g_heap_end = 0;
static uint32_t g_alloc_count = 0;
static uint32_t g_dealloc_count = 0;

static void *heap_bump(uint32_t bytes) {
    bytes = (bytes + 15u) & ~15u;
    if (g_heap_pos == 0) {
        uint32_t cur_pages = (uint32_t)__builtin_wasm_memory_size(0);
        int32_t prev = __builtin_wasm_memory_grow(0, 4);
        if (prev < 0) __builtin_trap();
        g_heap_pos = (uint32_t)prev * WASM_PAGE_SIZE;
        g_heap_end = (cur_pages + 4u) * WASM_PAGE_SIZE;
    }
    if (g_heap_pos + bytes > g_heap_end) {
        uint32_t need = (g_heap_pos + bytes) - g_heap_end;
        uint32_t pages = (need + WASM_PAGE_SIZE - 1u) / WASM_PAGE_SIZE;
        if (pages < 2) pages = 2;
        int32_t prev = __builtin_wasm_memory_grow(0, pages);
        if (prev < 0) __builtin_trap();
        g_heap_end += pages * WASM_PAGE_SIZE;
    }
    void *p = (void *)(uintptr_t)g_heap_pos;
    g_heap_pos += bytes;
    return p;
}

static uint32_t size_to_class(uint32_t total) {
    uint32_t cls = 0;
    uint32_t cap = 1u << MIN_CLASS_SHIFT;
    while (cls < NUM_CLASSES && cap < total) {
        cls++;
        cap <<= 1;
    }
    return cls;
}

void *roc_alloc(size_t length, size_t alignment) {
    g_alloc_count++;
    if (alignment < 16) alignment = 16;
    uint32_t req = (uint32_t)length;
    if (req == 0) req = 1;
    uint32_t total = req + (uint32_t)sizeof(AllocHeader) + (uint32_t)alignment;
    uint32_t cls = size_to_class(total);

    uint8_t *raw;
    if (cls < NUM_CLASSES && g_free_lists[cls] != NULL) {
        FreeNode *node = g_free_lists[cls];
        g_free_lists[cls] = node->next;
        raw = (uint8_t *)node;
    } else if (cls < NUM_CLASSES) {
        raw = (uint8_t *)heap_bump(1u << (MIN_CLASS_SHIFT + cls));
    } else {
        raw = (uint8_t *)heap_bump(total);
        cls = 0xFFFFFFFFu;
    }

    uintptr_t after_hdr = (uintptr_t)(raw + sizeof(AllocHeader));
    uintptr_t aligned = (after_hdr + (alignment - 1u)) & ~(alignment - 1u);
    AllocHeader *hdr = ((AllocHeader *)aligned) - 1;
    hdr->class_idx = cls;
    hdr->size = req;
    hdr->base_off = (uint32_t)(aligned - (uintptr_t)raw);
    hdr->_pad = 0;
    return (void *)aligned;
}

void roc_dealloc(void *ptr, size_t alignment) {
    (void)alignment;
    if (ptr == NULL) return;
    g_dealloc_count++;
    AllocHeader *hdr = ((AllocHeader *)ptr) - 1;
    uint32_t cls = hdr->class_idx;
    if (cls < NUM_CLASSES) {
        uint8_t *raw = ((uint8_t *)ptr) - hdr->base_off;
        FreeNode *node = (FreeNode *)raw;
        node->next = g_free_lists[cls];
        g_free_lists[cls] = node;
    }
}

void *roc_realloc(void *ptr, size_t new_length, size_t alignment) {
    if (ptr == NULL) return roc_alloc(new_length, alignment);
    AllocHeader *hdr = ((AllocHeader *)ptr) - 1;
    uint32_t old_size = hdr->size;
    void *next = roc_alloc(new_length, alignment);
    uint32_t copy_n = old_size < (uint32_t)new_length ? old_size : (uint32_t)new_length;
    uint8_t *dst = (uint8_t *)next;
    const uint8_t *src = (const uint8_t *)ptr;
    for (uint32_t i = 0; i < copy_n; i++) dst[i] = src[i];
    roc_dealloc(ptr, alignment);
    return next;
}

void roc_dbg(const uint8_t *bytes, size_t len) {
    gb_dbg(bytes, (uint32_t)len);
}

void roc_expect_failed(const uint8_t *bytes, size_t len) {
    gb_panic(bytes, (uint32_t)len);
    __builtin_trap();
}

void roc_crashed(const uint8_t *bytes, size_t len) {
    gb_panic(bytes, (uint32_t)len);
    __builtin_trap();
}

/* ---- RocStr & RocList (wasm32 12-byte layout) unpacking & RC release ---- */

typedef struct {
    uint32_t bytes_ptr;
    uint32_t cap_or_alloc;
    uint32_t length;
} RocStr;

typedef struct {
    uint32_t bytes_ptr;
    uint32_t length;
    uint32_t cap_or_alloc;
} RocList;

static void roc_list_decref(const RocList *l) {
    if (l->bytes_ptr == 0) return;
    uint32_t alloc_data_ptr;
    if ((l->cap_or_alloc & 1u) != 0) {
        alloc_data_ptr = (l->cap_or_alloc & ~1u);
    } else {
        alloc_data_ptr = l->bytes_ptr;
    }
    if (alloc_data_ptr < 4u) return;

    int32_t *rc_ptr = (int32_t *)(uintptr_t)(alloc_data_ptr - 4u);
    int32_t rc = *rc_ptr;
    if (rc == 0) return; /* static constant */
    if (rc == (int32_t)0x80000000u) {
        roc_dealloc((void *)rc_ptr, 4);
    } else if (rc < 0) {
        *rc_ptr = rc - 1;
    }
}

static void roc_str_view(const RocStr *s, const uint8_t **out_ptr, uint32_t *out_len) {
    const uint8_t *raw = (const uint8_t *)s;
    uint8_t last = raw[11];
    if ((last & 0x80u) != 0) {
        *out_ptr = raw;
        *out_len = (uint32_t)(last & 0x7Fu);
    } else {
        *out_ptr = (const uint8_t *)(uintptr_t)s->bytes_ptr;
        *out_len = s->length;
    }
}

static void roc_str_decref(const RocStr *s) {
    const uint8_t *raw = (const uint8_t *)s;
    if ((raw[11] & 0x80u) != 0) return;
    if (s->bytes_ptr == 0) return;

    uint32_t alloc_data_ptr;
    if ((s->cap_or_alloc & 1u) != 0) {
        alloc_data_ptr = (s->cap_or_alloc & ~1u);
    } else {
        alloc_data_ptr = s->bytes_ptr;
    }
    if (alloc_data_ptr < 4u) return;

    int32_t *rc_ptr = (int32_t *)(uintptr_t)(alloc_data_ptr - 4u);
    int32_t rc = *rc_ptr;
    if (rc == 0) return; /* static string constant */
    if (rc == (int32_t)0x80000000u) {
        roc_dealloc((void *)rc_ptr, 4);
    } else if (rc < 0) {
        *rc_ptr = rc - 1;
    }
}

/* ---- Hosted functions called by the Roc platform ---- */

void roc_gb_draw_rect(float x, float y, float w, float h, uint32_t rgba) {
    gb_draw_rect(x, y, w, h, rgba);
}

void roc_gb_draw_circle(float x, float y, float r, uint32_t rgba, uint8_t filled) {
    gb_draw_circle(x, y, r, rgba, filled ? 1 : 0);
}

void roc_gb_draw_line(float x1, float y1, float x2, float y2, float thickness, uint32_t rgba) {
    gb_draw_line(x1, y1, x2, y2, thickness, rgba);
}

void roc_gb_draw_text(RocStr text, float x, float y, uint32_t rgba, uint32_t align, uint32_t scale) {
    const uint8_t *ptr;
    uint32_t len;
    roc_str_view(&text, &ptr, &len);
    gb_draw_text(ptr, len, x, y, rgba, (int32_t)align, (int32_t)scale);
    roc_str_decref(&text);
}

void roc_gb_draw_sprite(RocStr id, float x, float y, uint32_t anchor, uint8_t flip, uint8_t flash, float scale) {
    const uint8_t *ptr;
    uint32_t len;
    roc_str_view(&id, &ptr, &len);
    gb_draw_sprite(ptr, len, x, y, (int32_t)anchor, flip ? 1 : 0, flash ? 1 : 0, scale);
    roc_str_decref(&id);
}

void roc_gb_set_alpha(float alpha) {
    gb_set_alpha(alpha);
}

void roc_gb_play_sfx(RocStr cue) {
    const uint8_t *ptr;
    uint32_t len;
    roc_str_view(&cue, &ptr, &len);
    gb_play_sfx(ptr, len);
    roc_str_decref(&cue);
}

void roc_gb_set_music(RocStr track) {
    const uint8_t *ptr;
    uint32_t len;
    roc_str_view(&track, &ptr, &len);
    gb_set_music(ptr, len);
    roc_str_decref(&track);
}

void roc_gb_register_sprites_pb(RocList pb_bytes) {
    if (pb_bytes.length > 0 && pb_bytes.bytes_ptr != 0) {
        gb_register_sprites_pb((const uint8_t *)(uintptr_t)pb_bytes.bytes_ptr, pb_bytes.length);
    }
    roc_list_decref(&pb_bytes);
}

void roc_gb_register_audio_pb(RocList pb_bytes) {
    if (pb_bytes.length > 0 && pb_bytes.bytes_ptr != 0) {
        gb_register_audio_pb((const uint8_t *)(uintptr_t)pb_bytes.bytes_ptr, pb_bytes.length);
    }
    roc_list_decref(&pb_bytes);
}

void roc_gb_save_state(RocStr state_str) {
    const uint8_t *ptr;
    uint32_t len;
    roc_str_view(&state_str, &ptr, &len);
    if (len > 0) {
        gb_save_state(ptr, len);
    }
    roc_str_decref(&state_str);
}

static RocStr load_saved_roc_str(void) {
    RocStr s = {0, 0, 0};
    uint32_t len = gb_load_state(NULL, 0);
    if (len > 65536u) {
        len = 65536u;
    }
    if (len <= 11u) {
        uint8_t *raw = (uint8_t *)&s;
        if (len > 0) {
            len = gb_load_state(raw, len);
            if (len > 11u) len = 11u;
        }
        raw[11] = (uint8_t)(0x80u | len);
        return s;
    }
    uint8_t *buf = (uint8_t *)roc_alloc(4u + len, 4u);
    *(int32_t *)buf = (int32_t)0x80000000u; /* unique refcount = 1 */
    uint32_t got = gb_load_state(buf + 4u, len);
    if (got > len) got = len;
    s.bytes_ptr = (uint32_t)(uintptr_t)(buf + 4u);
    s.cap_or_alloc = len;
    s.length = got;
    return s;
}

/* ---- Roc entrypoints & exported WASM cartridge API ---- */

extern void *roc_init(uint32_t seed, uint32_t theme_id, int64_t epoch_ms, RocStr saved);
extern void *roc_step(void *boxed_model, float dt_ms, uint32_t pad_mask, int32_t lx, int32_t ly, int32_t rx, int32_t ry);

static void *g_model = NULL;

__attribute__((export_name("gb_init")))
void gb_init(uint32_t seed, uint32_t theme_id) {
    RocStr saved = load_saved_roc_str();
    g_model = roc_init(seed, theme_id, gb_epoch_ms(), saved);
}

__attribute__((export_name("gb_step")))
void gb_step(float dt_ms, uint32_t pad_mask, int32_t lx, int32_t ly, int32_t rx, int32_t ry) {
    g_model = roc_step(g_model, dt_ms, pad_mask, lx, ly, rx, ry);
}

__attribute__((export_name("gb_alloc_count")))
uint32_t gb_alloc_count(void) {
    return g_alloc_count;
}

__attribute__((export_name("gb_dealloc_count")))
uint32_t gb_dealloc_count(void) {
    return g_dealloc_count;
}
