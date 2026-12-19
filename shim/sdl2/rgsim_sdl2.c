/*
 * librgsim_sdl2.so — Transparent LD_PRELOAD bridge for unmodified Linux SDL2 apps.
 *
 * When RG_SDL_SIM_ADDR=<host:port> is set (alongside SDL_VIDEODRIVER=dummy and
 * SDL_AUDIODRIVER=dummy), this interposer captures rendered RGBA8888 frames,
 * push and callback PCM audio, and injects live RG35XX Pro virtual controller
 * inputs (muOS-Keys) over the simproto binary TCP stream.
 *
 * When RG_SDL_SIM_ADDR is unset, all calls forward directly to libSDL2 unchanged.
 */

#define _GNU_SOURCE
#include <SDL.h>
#include <arpa/inet.h>
#include <dlfcn.h>
#include <errno.h>
#include <netdb.h>
#include <netinet/tcp.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

/* simproto wire constants (matching internal/simproto/proto.go) */
#define SIM_MSG_HELLO 1
#define SIM_MSG_FRAME 2
#define SIM_MSG_AUDIO 3
#define SIM_MSG_INPUT 4

#define BTN_UP     (1u << 0)
#define BTN_DOWN   (1u << 1)
#define BTN_LEFT   (1u << 2)
#define BTN_RIGHT  (1u << 3)
#define BTN_A      (1u << 4)
#define BTN_B      (1u << 5)
#define BTN_X      (1u << 6)
#define BTN_Y      (1u << 7)
#define BTN_L1     (1u << 8)
#define BTN_R1     (1u << 9)
#define BTN_L2     (1u << 10)
#define BTN_R2     (1u << 11)
#define BTN_SELECT (1u << 12)
#define BTN_START  (1u << 13)
#define BTN_MENU   (1u << 14)
#define BTN_QUIT   (1u << 15)

#define VIRTUAL_JOY_ID ((SDL_JoystickID)9999)
#define EVENT_QUEUE_CAP 128

typedef struct {
    uint16_t buttons;
    int16_t left_x;
    int16_t left_y;
    int16_t right_x;
    int16_t right_y;
    uint8_t controllers_open;
    uint8_t hw_flags;
    uint8_t battery_pct;
    uint8_t brightness;
    uint8_t volume_pct;
} sim_input_t;

typedef struct {
    SDL_AudioDeviceID dev;
    int freq;
    SDL_AudioFormat format;
    uint8_t channels;
    SDL_AudioCallback user_cb;
    void *user_data;
} sim_audio_ctx_t;

/* Real libSDL2 function pointers resolved via dlsym(RTLD_NEXT, ...) */
static int (*real_SDL_Init)(Uint32) = NULL;
static void (*real_SDL_Quit)(void) = NULL;
static SDL_Window *(*real_SDL_CreateWindow)(const char *, int, int, int, int, Uint32) = NULL;
static void (*real_SDL_RenderPresent)(SDL_Renderer *) = NULL;
static int (*real_SDL_GetRendererOutputSize)(SDL_Renderer *, int *, int *) = NULL;
static int (*real_SDL_RenderReadPixels)(SDL_Renderer *, const SDL_Rect *, Uint32, void *, int) = NULL;
static int (*real_SDL_UpdateWindowSurface)(SDL_Window *) = NULL;
static SDL_Surface *(*real_SDL_GetWindowSurface)(SDL_Window *) = NULL;
static SDL_Surface *(*real_SDL_ConvertSurfaceFormat)(SDL_Surface *, Uint32, Uint32) = NULL;
static void (*real_SDL_FreeSurface)(SDL_Surface *) = NULL;
static SDL_AudioDeviceID (*real_SDL_OpenAudioDevice)(const char *, int, const SDL_AudioSpec *, SDL_AudioSpec *, int) = NULL;
static int (*real_SDL_QueueAudio)(SDL_AudioDeviceID, const void *, Uint32) = NULL;
static Uint32 (*real_SDL_GetQueuedAudioSize)(SDL_AudioDeviceID) = NULL;
static void (*real_SDL_ClearQueuedAudio)(SDL_AudioDeviceID) = NULL;
static void (*real_SDL_CloseAudioDevice)(SDL_AudioDeviceID) = NULL;
static int (*real_SDL_PollEvent)(SDL_Event *) = NULL;
static int (*real_SDL_NumJoysticks)(void) = NULL;
static SDL_bool (*real_SDL_IsGameController)(int) = NULL;
static SDL_GameController *(*real_SDL_GameControllerOpen)(int) = NULL;
static void (*real_SDL_GameControllerClose)(SDL_GameController *) = NULL;
static SDL_Joystick *(*real_SDL_GameControllerGetJoystick)(SDL_GameController *) = NULL;
static SDL_JoystickID (*real_SDL_JoystickInstanceID)(SDL_Joystick *) = NULL;
static const char *(*real_SDL_GameControllerName)(SDL_GameController *) = NULL;
static Uint8 (*real_SDL_GameControllerGetButton)(SDL_GameController *, SDL_GameControllerButton) = NULL;
static Sint16 (*real_SDL_GameControllerGetAxis)(SDL_GameController *, SDL_GameControllerAxis) = NULL;

/* Global shim state */
static pthread_once_t g_init_once = PTHREAD_ONCE_INIT;
static pthread_mutex_t g_write_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_input_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_audio_mu = PTHREAD_MUTEX_INITIALIZER;

static int g_active = 0;
static int g_sock = -1;
static int g_hello_sent = 0;
static int g_width = 640;
static int g_height = 480;
static int g_sample_rate = 44100;
static char g_app_name[128] = "SDL2 App";

static uint64_t g_frame_num = 0;
static uint64_t g_last_frame_us = 0;
static uint64_t g_fps_window_start_us = 0;
static uint32_t g_fps_window_frames = 0;
static double g_measured_fps = 60.0;

static uint8_t *g_frame_buf = NULL;
static size_t g_frame_buf_cap = 0;

static sim_audio_ctx_t g_audio_ctx = {0};
static int16_t *g_pcm_buf = NULL;
static size_t g_pcm_buf_cap = 0;

static sim_input_t g_input = {0};
static sim_input_t g_prev_input = {0};
static SDL_Event g_events[EVENT_QUEUE_CAP];
static int g_ev_head = 0;
static int g_ev_tail = 0;

static int g_virtual_ctrl_sentinel = 0x52473335;

static uint64_t monotonic_us(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000ULL + (uint64_t)(ts.tv_nsec / 1000L);
}

static void put_be32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)((v >> 24) & 0xFF);
    p[1] = (uint8_t)((v >> 16) & 0xFF);
    p[2] = (uint8_t)((v >> 8) & 0xFF);
    p[3] = (uint8_t)(v & 0xFF);
}

static uint32_t get_be32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

static void put_le16(uint8_t *p, uint16_t v) {
    p[0] = (uint8_t)(v & 0xFF);
    p[1] = (uint8_t)((v >> 8) & 0xFF);
}

static uint16_t get_le16(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static void put_le32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v & 0xFF);
    p[1] = (uint8_t)((v >> 8) & 0xFF);
    p[2] = (uint8_t)((v >> 16) & 0xFF);
    p[3] = (uint8_t)((v >> 24) & 0xFF);
}

static void put_le64(uint8_t *p, uint64_t v) {
    for (int i = 0; i < 8; i++) {
        p[i] = (uint8_t)((v >> (i * 8)) & 0xFF);
    }
}

static int send_all(int fd, const void *buf, size_t len) {
    const uint8_t *p = (const uint8_t *)buf;
    while (len > 0) {
        ssize_t n = send(fd, p, len, MSG_NOSIGNAL);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            return -1;
        }
        p += n;
        len -= (size_t)n;
    }
    return 0;
}

static int recv_all(int fd, void *buf, size_t len) {
    uint8_t *p = (uint8_t *)buf;
    while (len > 0) {
        ssize_t n = recv(fd, p, len, 0);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            return -1;
        }
        p += n;
        len -= (size_t)n;
    }
    return 0;
}

static int sim_send_msg(uint8_t type, const void *payload, uint32_t len) {
    pthread_mutex_lock(&g_write_mu);
    if (g_sock < 0) {
        pthread_mutex_unlock(&g_write_mu);
        return -1;
    }
    uint8_t hdr[5];
    hdr[0] = type;
    put_be32(hdr + 1, len);
    int rc = send_all(g_sock, hdr, 5);
    if (rc == 0 && len > 0) {
        rc = send_all(g_sock, payload, len);
    }
    pthread_mutex_unlock(&g_write_mu);
    return rc;
}

static void sim_send_hello_if_needed(int width, int height) {
    if (!g_active || g_sock < 0) return;
    if (g_hello_sent && width == g_width && height == g_height) return;
    if (width > 0) g_width = width;
    if (height > 0) g_height = height;

    /* Sanitize app_name quotes for JSON */
    char clean_name[128];
    size_t j = 0;
    for (size_t i = 0; g_app_name[i] != '\0' && j < sizeof(clean_name) - 1; i++) {
        char c = g_app_name[i];
        clean_name[j++] = (c == '"' || c == '\\') ? ' ' : c;
    }
    clean_name[j] = '\0';

    char json[512];
    int n = snprintf(json, sizeof(json),
        "{\"width\":%d,\"height\":%d,\"sample_rate\":%d,\"app_name\":\"%s (SDL2)\",\"goos\":\"linux\",\"goarch\":\"arm64\",\"pid\":%d}",
        g_width, g_height, g_sample_rate, clean_name, (int)getpid());
    if (n > 0 && (size_t)n < sizeof(json)) {
        if (sim_send_msg(SIM_MSG_HELLO, json, (uint32_t)n) == 0) {
            g_hello_sent = 1;
        }
    }
}

static void push_event_locked(const SDL_Event *ev) {
    int next = (g_ev_tail + 1) % EVENT_QUEUE_CAP;
    if (next == g_ev_head) return; /* queue full */
    g_events[g_ev_tail] = *ev;
    g_ev_tail = next;
}

static void synth_button_events_locked(uint16_t prev_btns, uint16_t cur_btns) {
    static const struct {
        uint16_t bit;
        SDL_GameControllerButton sdl_btn;
    } map[] = {
        { BTN_UP,     SDL_CONTROLLER_BUTTON_DPAD_UP },
        { BTN_DOWN,   SDL_CONTROLLER_BUTTON_DPAD_DOWN },
        { BTN_LEFT,   SDL_CONTROLLER_BUTTON_DPAD_LEFT },
        { BTN_RIGHT,  SDL_CONTROLLER_BUTTON_DPAD_RIGHT },
        { BTN_A,      SDL_CONTROLLER_BUTTON_A },
        { BTN_B,      SDL_CONTROLLER_BUTTON_B },
        { BTN_X,      SDL_CONTROLLER_BUTTON_X },
        { BTN_Y,      SDL_CONTROLLER_BUTTON_Y },
        { BTN_L1,     SDL_CONTROLLER_BUTTON_LEFTSHOULDER },
        { BTN_R1,     SDL_CONTROLLER_BUTTON_RIGHTSHOULDER },
        { BTN_SELECT, SDL_CONTROLLER_BUTTON_BACK },
        { BTN_START,  SDL_CONTROLLER_BUTTON_START },
        { BTN_MENU,   SDL_CONTROLLER_BUTTON_GUIDE },
    };

    uint16_t changed = prev_btns ^ cur_btns;
    if (changed == 0) return;

    for (size_t i = 0; i < sizeof(map) / sizeof(map[0]); i++) {
        if (changed & map[i].bit) {
            int down = (cur_btns & map[i].bit) != 0;
            SDL_Event ev;
            memset(&ev, 0, sizeof(ev));
            ev.type = down ? SDL_CONTROLLERBUTTONDOWN : SDL_CONTROLLERBUTTONUP;
            ev.cbutton.which = VIRTUAL_JOY_ID;
            ev.cbutton.button = (Uint8)map[i].sdl_btn;
            ev.cbutton.state = down ? SDL_PRESSED : SDL_RELEASED;
            push_event_locked(&ev);
        }
    }

    if ((changed & BTN_QUIT) && (cur_btns & BTN_QUIT)) {
        SDL_Event q;
        memset(&q, 0, sizeof(q));
        q.type = SDL_QUIT;
        push_event_locked(&q);
    }
}

static void *sim_reader_thread(void *arg) {
    (void)arg;
    uint8_t hdr[5];
    uint8_t payload[64];

    for (;;) {
        if (recv_all(g_sock, hdr, 5) != 0) break;
        uint8_t mt = hdr[0];
        uint32_t len = get_be32(hdr + 1);
        if (mt == SIM_MSG_INPUT && len >= 28 && len <= sizeof(payload)) {
            if (recv_all(g_sock, payload, len) != 0) break;
            sim_input_t next;
            next.buttons = get_le16(payload + 0);
            next.left_x = (int16_t)get_le16(payload + 2);
            next.left_y = (int16_t)get_le16(payload + 4);
            next.right_x = (int16_t)get_le16(payload + 6);
            next.right_y = (int16_t)get_le16(payload + 8);
            next.controllers_open = payload[10];
            next.hw_flags = payload[11];
            next.battery_pct = payload[12];
            next.brightness = payload[13];
            next.volume_pct = payload[14];

            pthread_mutex_lock(&g_input_mu);
            synth_button_events_locked(g_input.buttons, next.buttons);
            g_prev_input = g_input;
            g_input = next;
            pthread_mutex_unlock(&g_input_mu);
        } else {
            /* Drain unknown payload safely */
            uint8_t discard[256];
            while (len > 0) {
                uint32_t chunk = len > sizeof(discard) ? sizeof(discard) : len;
                if (recv_all(g_sock, discard, chunk) != 0) goto done;
                len -= chunk;
            }
        }
    }

done:
    pthread_mutex_lock(&g_input_mu);
    g_input.buttons |= BTN_QUIT;
    SDL_Event q;
    memset(&q, 0, sizeof(q));
    q.type = SDL_QUIT;
    push_event_locked(&q);
    pthread_mutex_unlock(&g_input_mu);
    return NULL;
}

static int connect_tcp(const char *addr_port) {
    char host[256];
    char port[32];
    const char *colon = strrchr(addr_port, ':');
    if (!colon || colon == addr_port) return -1;
    size_t hlen = (size_t)(colon - addr_port);
    if (hlen >= sizeof(host)) return -1;
    memcpy(host, addr_port, hlen);
    host[hlen] = '\0';
    snprintf(port, sizeof(port), "%s", colon + 1);

    struct addrinfo hints, *res = NULL;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    if (getaddrinfo(host, port, &hints, &res) != 0 || !res) return -1;

    int fd = -1;
    for (struct addrinfo *p = res; p != NULL; p = p->ai_next) {
        fd = socket(p->ai_family, p->ai_socktype, p->ai_protocol);
        if (fd < 0) continue;
        if (connect(fd, p->ai_addr, p->ai_addrlen) == 0) {
            int one = 1;
            setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
            break;
        }
        close(fd);
        fd = -1;
    }
    freeaddrinfo(res);
    return fd;
}

#define RESOLVE_SYM(name) do { \
    if (!real_##name) real_##name = dlsym(RTLD_NEXT, #name); \
} while (0)

static void init_shim(void) {
    RESOLVE_SYM(SDL_Init);
    RESOLVE_SYM(SDL_Quit);
    RESOLVE_SYM(SDL_CreateWindow);
    RESOLVE_SYM(SDL_RenderPresent);
    RESOLVE_SYM(SDL_GetRendererOutputSize);
    RESOLVE_SYM(SDL_RenderReadPixels);
    RESOLVE_SYM(SDL_UpdateWindowSurface);
    RESOLVE_SYM(SDL_GetWindowSurface);
    RESOLVE_SYM(SDL_ConvertSurfaceFormat);
    RESOLVE_SYM(SDL_FreeSurface);
    RESOLVE_SYM(SDL_OpenAudioDevice);
    RESOLVE_SYM(SDL_QueueAudio);
    RESOLVE_SYM(SDL_GetQueuedAudioSize);
    RESOLVE_SYM(SDL_ClearQueuedAudio);
    RESOLVE_SYM(SDL_CloseAudioDevice);
    RESOLVE_SYM(SDL_PollEvent);
    RESOLVE_SYM(SDL_NumJoysticks);
    RESOLVE_SYM(SDL_IsGameController);
    RESOLVE_SYM(SDL_GameControllerOpen);
    RESOLVE_SYM(SDL_GameControllerClose);
    RESOLVE_SYM(SDL_GameControllerGetJoystick);
    RESOLVE_SYM(SDL_JoystickInstanceID);
    RESOLVE_SYM(SDL_GameControllerName);
    RESOLVE_SYM(SDL_GameControllerGetButton);
    RESOLVE_SYM(SDL_GameControllerGetAxis);

    const char *addr = getenv("RG_SDL_SIM_ADDR");
    if (!addr || addr[0] == '\0') return;

    int fd = connect_tcp(addr);
    if (fd < 0) {
        fprintf(stderr, "[rgsim-sdl2] warning: failed to connect to %s\n", addr);
        return;
    }
    g_sock = fd;
    g_active = 1;
    g_last_frame_us = monotonic_us();
    g_fps_window_start_us = g_last_frame_us;

    pthread_t th;
    if (pthread_create(&th, NULL, sim_reader_thread, NULL) == 0) {
        pthread_detach(th);
    }
    fprintf(stderr, "[rgsim-sdl2] connected to RG35XX Pro simulator at %s\n", addr);
}

static void ensure_init(void) {
    pthread_once(&g_init_once, init_shim);
}

static void send_rgba_frame(const uint8_t *rgba, int w, int h) {
    if (!g_active || !rgba || w <= 0 || h <= 0) return;
    sim_send_hello_if_needed(w, h);

    uint64_t now_us = monotonic_us();
    if (g_frame_num == 0) {
        g_last_frame_us = now_us;
        g_fps_window_start_us = now_us;
        g_fps_window_frames = 0;
    }
    uint32_t dt_us = (uint32_t)(now_us - g_last_frame_us);
    g_last_frame_us = now_us;

    g_frame_num++;
    g_fps_window_frames++;
    uint64_t win_us = now_us - g_fps_window_start_us;
    if (win_us >= 500000ULL) {
        g_measured_fps = ((double)g_fps_window_frames * 1000000.0) / (double)win_us;
        g_fps_window_start_us = now_us;
        g_fps_window_frames = 0;
    }

    size_t pix_bytes = (size_t)w * (size_t)h * 4;
    size_t msg_bytes = 18 + pix_bytes;
    if (g_frame_buf_cap < msg_bytes) {
        uint8_t *nb = (uint8_t *)realloc(g_frame_buf, msg_bytes);
        if (!nb) return;
        g_frame_buf = nb;
        g_frame_buf_cap = msg_bytes;
    }

    put_le64(g_frame_buf + 0, g_frame_num);
    put_le32(g_frame_buf + 8, dt_us);
    put_le16(g_frame_buf + 12, (uint16_t)(g_measured_fps * 10.0));
    put_le16(g_frame_buf + 14, (uint16_t)w);
    put_le16(g_frame_buf + 16, (uint16_t)h);
    memcpy(g_frame_buf + 18, rgba, pix_bytes);

    sim_send_msg(SIM_MSG_FRAME, g_frame_buf, (uint32_t)msg_bytes);
}

static void forward_pcm_audio(const void *data, uint32_t byte_len, int freq, SDL_AudioFormat fmt, uint8_t channels) {
    if (!g_active || !data || byte_len == 0 || channels == 0) return;
    if (freq <= 0) freq = 44100;

    size_t sample_bytes = (size_t)(SDL_AUDIO_BITSIZE(fmt) / 8);
    if (sample_bytes == 0) return;
    size_t frames = byte_len / (sample_bytes * channels);
    if (frames == 0) return;

    pthread_mutex_lock(&g_audio_mu);
    size_t need_samples = frames + 1; /* +1 int16 slot for 2-byte sampleRate header */
    if (g_pcm_buf_cap < need_samples) {
        int16_t *nb = (int16_t *)realloc(g_pcm_buf, need_samples * sizeof(int16_t));
        if (!nb) {
            pthread_mutex_unlock(&g_audio_mu);
            return;
        }
        g_pcm_buf = nb;
        g_pcm_buf_cap = need_samples;
    }

    uint8_t *out_bytes = (uint8_t *)g_pcm_buf;
    put_le16(out_bytes, (uint16_t)freq);
    int16_t *dst = (int16_t *)(out_bytes + 2);

    if (fmt == AUDIO_S16LSB) {
        const int16_t *src = (const int16_t *)data;
        if (channels == 1) {
            memcpy(dst, src, frames * sizeof(int16_t));
        } else {
            for (size_t i = 0; i < frames; i++) {
                int32_t sum = 0;
                for (uint8_t c = 0; c < channels; c++) sum += src[i * channels + c];
                dst[i] = (int16_t)(sum / channels);
            }
        }
    } else if (fmt == AUDIO_F32LSB) {
        const float *src = (const float *)data;
        for (size_t i = 0; i < frames; i++) {
            float sum = 0.0f;
            for (uint8_t c = 0; c < channels; c++) sum += src[i * channels + c];
            float v = (sum / (float)channels) * 32767.0f;
            if (v > 32767.0f) v = 32767.0f;
            if (v < -32768.0f) v = -32768.0f;
            dst[i] = (int16_t)v;
        }
    } else if (fmt == AUDIO_U8) {
        const uint8_t *src = (const uint8_t *)data;
        for (size_t i = 0; i < frames; i++) {
            int32_t sum = 0;
            for (uint8_t c = 0; c < channels; c++) sum += ((int32_t)src[i * channels + c] - 128) * 256;
            dst[i] = (int16_t)(sum / channels);
        }
    } else {
        pthread_mutex_unlock(&g_audio_mu);
        return;
    }

    sim_send_msg(SIM_MSG_AUDIO, out_bytes, (uint32_t)(2 + frames * 2));
    pthread_mutex_unlock(&g_audio_mu);
}

static void rgsim_audio_callback_trampoline(void *userdata, Uint8 *stream, int len) {
    sim_audio_ctx_t *ctx = (sim_audio_ctx_t *)userdata;
    if (ctx && ctx->user_cb) {
        ctx->user_cb(ctx->user_data, stream, len);
        if (len > 0) {
            forward_pcm_audio(stream, (uint32_t)len, ctx->freq, ctx->format, ctx->channels);
        }
    }
}

/* ========================= Intercepted SDL2 API ========================= */

int SDL_Init(Uint32 flags) {
    ensure_init();
    return real_SDL_Init(flags);
}

void SDL_Quit(void) {
    ensure_init();
    if (g_active && g_sock >= 0) {
        shutdown(g_sock, SHUT_RDWR);
        close(g_sock);
        g_sock = -1;
        g_active = 0;
    }
    real_SDL_Quit();
}

SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, Uint32 flags) {
    ensure_init();
    if (g_active) {
        if (title && title[0] != '\0') {
            snprintf(g_app_name, sizeof(g_app_name), "%s", title);
        }
        /* Match RG35XX Pro's real 640x480 IPS panel instead of SDL dummy's 1024x768 desktop. */
        if (flags & (SDL_WINDOW_FULLSCREEN | SDL_WINDOW_FULLSCREEN_DESKTOP)) {
            flags &= ~(Uint32)(SDL_WINDOW_FULLSCREEN | SDL_WINDOW_FULLSCREEN_DESKTOP);
            if (w <= 0 || h <= 0) {
                w = 640;
                h = 480;
            }
        }
        if (w > 0 && h > 0) {
            g_width = w;
            g_height = h;
        }
    }
    return real_SDL_CreateWindow(title, x, y, w, h, flags);
}

void SDL_RenderPresent(SDL_Renderer *renderer) {
    ensure_init();
    real_SDL_RenderPresent(renderer);
    if (!g_active || !renderer || !real_SDL_GetRendererOutputSize || !real_SDL_RenderReadPixels) return;

    int w = 0, h = 0;
    if (real_SDL_GetRendererOutputSize(renderer, &w, &h) != 0 || w <= 0 || h <= 0) return;

    size_t pix_bytes = (size_t)w * (size_t)h * 4;
    static uint8_t *read_buf = NULL;
    static size_t read_cap = 0;
    if (read_cap < pix_bytes) {
        uint8_t *nb = (uint8_t *)realloc(read_buf, pix_bytes);
        if (!nb) return;
        read_buf = nb;
        read_cap = pix_bytes;
    }

    if (real_SDL_RenderReadPixels(renderer, NULL, SDL_PIXELFORMAT_ABGR8888, read_buf, w * 4) == 0) {
        send_rgba_frame(read_buf, w, h);
    }
}

int SDL_UpdateWindowSurface(SDL_Window *window) {
    ensure_init();
    int rc = real_SDL_UpdateWindowSurface(window);
    if (rc == 0 && g_active && window && real_SDL_GetWindowSurface && real_SDL_ConvertSurfaceFormat && real_SDL_FreeSurface) {
        SDL_Surface *surf = real_SDL_GetWindowSurface(window);
        if (surf && surf->w > 0 && surf->h > 0) {
            SDL_Surface *rgba = real_SDL_ConvertSurfaceFormat(surf, SDL_PIXELFORMAT_ABGR8888, 0);
            if (rgba) {
                send_rgba_frame((const uint8_t *)rgba->pixels, rgba->w, rgba->h);
                real_SDL_FreeSurface(rgba);
            }
        }
    }
    return rc;
}

SDL_AudioDeviceID SDL_OpenAudioDevice(const char *device, int iscapture, const SDL_AudioSpec *desired, SDL_AudioSpec *obtained, int allowed_changes) {
    ensure_init();
    if (!g_active || iscapture || !desired) {
        return real_SDL_OpenAudioDevice(device, iscapture, desired, obtained, allowed_changes);
    }

    SDL_AudioSpec mod = *desired;
    int wrapped_cb = 0;
    if (desired->callback != NULL) {
        g_audio_ctx.user_cb = desired->callback;
        g_audio_ctx.user_data = desired->userdata;
        mod.callback = rgsim_audio_callback_trampoline;
        mod.userdata = &g_audio_ctx;
        wrapped_cb = 1;
    }

    SDL_AudioSpec have;
    memset(&have, 0, sizeof(have));
    SDL_AudioDeviceID dev = real_SDL_OpenAudioDevice(device, iscapture, &mod, &have, allowed_changes);
    if (dev != 0) {
        g_audio_ctx.dev = dev;
        g_audio_ctx.freq = have.freq > 0 ? have.freq : desired->freq;
        g_audio_ctx.format = have.format != 0 ? have.format : desired->format;
        g_audio_ctx.channels = have.channels > 0 ? have.channels : desired->channels;
        if (!wrapped_cb) {
            g_audio_ctx.user_cb = NULL;
            g_audio_ctx.user_data = NULL;
        }
        g_sample_rate = g_audio_ctx.freq;
        if (obtained) {
            *obtained = have;
            if (wrapped_cb) {
                obtained->callback = desired->callback;
                obtained->userdata = desired->userdata;
            }
        }
    }
    return dev;
}

int SDL_QueueAudio(SDL_AudioDeviceID dev, const void *data, Uint32 len) {
    ensure_init();
    if (g_active && dev == g_audio_ctx.dev && g_audio_ctx.user_cb == NULL) {
        forward_pcm_audio(data, len, g_audio_ctx.freq, g_audio_ctx.format, g_audio_ctx.channels);
        return 0;
    }
    return real_SDL_QueueAudio(dev, data, len);
}

Uint32 SDL_GetQueuedAudioSize(SDL_AudioDeviceID dev) {
    ensure_init();
    if (g_active && dev == g_audio_ctx.dev) {
        return 0;
    }
    return real_SDL_GetQueuedAudioSize(dev);
}

void SDL_CloseAudioDevice(SDL_AudioDeviceID dev) {
    ensure_init();
    if (g_active && dev == g_audio_ctx.dev) {
        memset(&g_audio_ctx, 0, sizeof(g_audio_ctx));
    }
    real_SDL_CloseAudioDevice(dev);
}

int SDL_PollEvent(SDL_Event *event) {
    ensure_init();
    if (g_active) {
        pthread_mutex_lock(&g_input_mu);
        if (g_ev_head != g_ev_tail) {
            if (event) *event = g_events[g_ev_head];
            g_ev_head = (g_ev_head + 1) % EVENT_QUEUE_CAP;
            pthread_mutex_unlock(&g_input_mu);
            return 1;
        }
        pthread_mutex_unlock(&g_input_mu);
    }
    return real_SDL_PollEvent(event);
}

int SDL_NumJoysticks(void) {
    ensure_init();
    int n = real_SDL_NumJoysticks();
    if (g_active && n < 1) return 1;
    return n;
}

SDL_bool SDL_IsGameController(int joystick_index) {
    ensure_init();
    if (g_active && joystick_index == 0) return SDL_TRUE;
    return real_SDL_IsGameController(joystick_index);
}

SDL_GameController *SDL_GameControllerOpen(int joystick_index) {
    ensure_init();
    if (g_active && joystick_index == 0) {
        return (SDL_GameController *)&g_virtual_ctrl_sentinel;
    }
    return real_SDL_GameControllerOpen(joystick_index);
}

void SDL_GameControllerClose(SDL_GameController *gamecontroller) {
    ensure_init();
    if (g_active && gamecontroller == (SDL_GameController *)&g_virtual_ctrl_sentinel) return;
    real_SDL_GameControllerClose(gamecontroller);
}

SDL_Joystick *SDL_GameControllerGetJoystick(SDL_GameController *gamecontroller) {
    ensure_init();
    if (g_active && gamecontroller == (SDL_GameController *)&g_virtual_ctrl_sentinel) {
        return (SDL_Joystick *)&g_virtual_ctrl_sentinel;
    }
    return real_SDL_GameControllerGetJoystick(gamecontroller);
}

SDL_JoystickID SDL_JoystickInstanceID(SDL_Joystick *joystick) {
    ensure_init();
    if (g_active && joystick == (SDL_Joystick *)&g_virtual_ctrl_sentinel) {
        return VIRTUAL_JOY_ID;
    }
    return real_SDL_JoystickInstanceID(joystick);
}

const char *SDL_GameControllerName(SDL_GameController *gamecontroller) {
    ensure_init();
    if (g_active && gamecontroller == (SDL_GameController *)&g_virtual_ctrl_sentinel) {
        return "muOS-Keys";
    }
    return real_SDL_GameControllerName(gamecontroller);
}

Uint8 SDL_GameControllerGetButton(SDL_GameController *gamecontroller, SDL_GameControllerButton button) {
    ensure_init();
    if (!g_active || gamecontroller != (SDL_GameController *)&g_virtual_ctrl_sentinel) {
        return real_SDL_GameControllerGetButton(gamecontroller, button);
    }

    pthread_mutex_lock(&g_input_mu);
    uint16_t b = g_input.buttons;
    pthread_mutex_unlock(&g_input_mu);

    switch (button) {
        case SDL_CONTROLLER_BUTTON_DPAD_UP:       return (b & BTN_UP) != 0;
        case SDL_CONTROLLER_BUTTON_DPAD_DOWN:     return (b & BTN_DOWN) != 0;
        case SDL_CONTROLLER_BUTTON_DPAD_LEFT:     return (b & BTN_LEFT) != 0;
        case SDL_CONTROLLER_BUTTON_DPAD_RIGHT:    return (b & BTN_RIGHT) != 0;
        case SDL_CONTROLLER_BUTTON_A:             return (b & BTN_A) != 0;
        case SDL_CONTROLLER_BUTTON_B:             return (b & BTN_B) != 0;
        case SDL_CONTROLLER_BUTTON_X:             return (b & BTN_X) != 0;
        case SDL_CONTROLLER_BUTTON_Y:             return (b & BTN_Y) != 0;
        case SDL_CONTROLLER_BUTTON_LEFTSHOULDER:  return (b & BTN_L1) != 0;
        case SDL_CONTROLLER_BUTTON_RIGHTSHOULDER: return (b & BTN_R1) != 0;
        case SDL_CONTROLLER_BUTTON_BACK:          return (b & BTN_SELECT) != 0;
        case SDL_CONTROLLER_BUTTON_START:         return (b & BTN_START) != 0;
        case SDL_CONTROLLER_BUTTON_GUIDE:         return (b & BTN_MENU) != 0;
        default: return 0;
    }
}

Sint16 SDL_GameControllerGetAxis(SDL_GameController *gamecontroller, SDL_GameControllerAxis axis) {
    ensure_init();
    if (!g_active || gamecontroller != (SDL_GameController *)&g_virtual_ctrl_sentinel) {
        return real_SDL_GameControllerGetAxis(gamecontroller, axis);
    }

    pthread_mutex_lock(&g_input_mu);
    sim_input_t in = g_input;
    pthread_mutex_unlock(&g_input_mu);

    switch (axis) {
        case SDL_CONTROLLER_AXIS_LEFTX:        return in.left_x;
        case SDL_CONTROLLER_AXIS_LEFTY:        return in.left_y;
        case SDL_CONTROLLER_AXIS_RIGHTX:       return in.right_x;
        case SDL_CONTROLLER_AXIS_RIGHTY:       return in.right_y;
        case SDL_CONTROLLER_AXIS_TRIGGERLEFT:  return (in.buttons & BTN_L2) ? 32767 : 0;
        case SDL_CONTROLLER_AXIS_TRIGGERRIGHT: return (in.buttons & BTN_R2) ? 32767 : 0;
        default: return 0;
    }
}
