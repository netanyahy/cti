#include "state.h"

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

/* Discord IPC opcodes */
enum {
    RPC_OP_HANDSHAKE = 0,
    RPC_OP_FRAME = 1,
    RPC_OP_CLOSE = 2,
    RPC_OP_PING = 3,
    RPC_OP_PONG = 4
};

static int g_rpc_fd = -1;
static int g_rpc_ready = 0;
static time_t g_rpc_start_ts = 0;
static time_t g_rpc_last_try = 0;
static time_t g_rpc_last_send = 0;
static unsigned int g_rpc_nonce = 1;
static char g_last_details[160];
static char g_last_state[160];

static void rpc_close(void) {
    if (g_rpc_fd >= 0) {
        close(g_rpc_fd);
        g_rpc_fd = -1;
    }
    g_rpc_ready = 0;
    g_last_details[0] = '\0';
    g_last_state[0] = '\0';
}

static int rpc_send_packet(uint32_t op, const char *json) {
    if (g_rpc_fd < 0 || !json) return -1;
    size_t len = strlen(json);
    if (len > 4096) return -1;
    unsigned char hdr[8];
    uint32_t ulen = (uint32_t)len;
    memcpy(hdr, &op, 4);
    memcpy(hdr + 4, &ulen, 4);

    ssize_t w1 = write(g_rpc_fd, hdr, 8);
    if (w1 != 8) {
        if (w1 < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return 0;
        return -1;
    }
    size_t off = 0;
    while (off < len) {
        ssize_t w = write(g_rpc_fd, json + off, len - off);
        if (w <= 0) {
            if (w < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) continue;
            return -1;
        }
        off += (size_t)w;
    }
    return 0;
}

static void rpc_drain_incoming(void) {
    if (g_rpc_fd < 0) return;
    unsigned char buf[1024];
    for (;;) {
        ssize_t r = read(g_rpc_fd, buf, sizeof(buf));
        if (r > 0) {
            /* Once Discord replies to handshake, mark ready */
            if (!g_rpc_ready) g_rpc_ready = 1;
            continue;
        }
        if (r == 0) {
            rpc_close();
            return;
        }
        if (errno == EAGAIN || errno == EWOULDBLOCK) return;
        rpc_close();
        return;
    }
}

static int rpc_try_connect_dir(const char *dir) {
    if (!dir || !dir[0]) return -1;
    for (int i = 0; i < 10; i++) {
        struct sockaddr_un addr;
        memset(&addr, 0, sizeof(addr));
        addr.sun_family = AF_UNIX;
        int n = snprintf(addr.sun_path, sizeof(addr.sun_path), "%s/discord-ipc-%d", dir, i);
        if (n <= 0 || (size_t)n >= sizeof(addr.sun_path)) continue;

        int fd = socket(AF_UNIX, SOCK_STREAM, 0);
        if (fd < 0) continue;
        int flags = fcntl(fd, F_GETFL, 0);
        if (flags >= 0) fcntl(fd, F_SETFL, flags | O_NONBLOCK);
#ifdef FD_CLOEXEC
        int fdflags = fcntl(fd, F_GETFD, 0);
        if (fdflags >= 0) fcntl(fd, F_SETFD, fdflags | FD_CLOEXEC);
#endif
        if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
            return fd;
        }
        close(fd);
    }
    return -1;
}

static void rpc_connect(void) {
    if (!E.cfg.discord_rpc || !E.cfg.discord_client_id[0]) return;
    int fd = -1;
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    if (xdg && xdg[0]) fd = rpc_try_connect_dir(xdg);
    if (fd < 0) fd = rpc_try_connect_dir("/tmp");
    if (fd < 0) fd = rpc_try_connect_dir(getenv("TMPDIR"));
    if (fd < 0) return;

    g_rpc_fd = fd;
    g_rpc_ready = 0;
    char hs[256];
    snprintf(hs, sizeof(hs), "{\"v\":1,\"client_id\":\"%s\"}", E.cfg.discord_client_id);
    if (rpc_send_packet(RPC_OP_HANDSHAKE, hs) < 0) {
        rpc_close();
    }
}

static void rpc_json_escape(const char *src, char *dst, size_t dst_sz) {
#if defined(__x86_64__)
    cti_asm_json_escape_buf(src, dst, dst_sz);
#else
    size_t j = 0;
    for (size_t i = 0; src && src[i] && j + 2 < dst_sz; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c == '"' || c == '\\') {
            dst[j++] = '\\';
            dst[j++] = (char)c;
        } else if (c == '\n' || c == '\r' || c == '\t') {
            dst[j++] = ' ';
        } else if (c >= 0x20) {
            dst[j++] = (char)c;
        }
    }
    dst[j] = '\0';
#endif
}

static int ext_is(const char *base, const char *ext) {
#if defined(__x86_64__)
    return cti_asm_has_ext(base, ext);
#else
    size_t bl = strlen(base), el = strlen(ext);
    return bl >= el && strcmp(base + bl - el, ext) == 0;
#endif
}

static const char *RPC_ICON_BASE = "https://img.icons8.com/color/512/";

typedef struct {
    const char *label;
    const char *icon;
} RpcLangInfo;

static RpcLangInfo detect_lang_info(const char *base) {
    if (!base || !base[0]) return (RpcLangInfo){ "Text", "txt" };
    if (strcmp(base, "Makefile") == 0 || strcmp(base, "makefile") == 0) return (RpcLangInfo){ "Makefile", "source-code" };
    if (strcmp(base, "Dockerfile") == 0) return (RpcLangInfo){ "Docker", "docker" };
    if (strcmp(base, "CMakeLists.txt") == 0) return (RpcLangInfo){ "CMake", "settings" };
    if (ext_is(base, ".html") || ext_is(base, ".htm")) return (RpcLangInfo){ "HTML", "html-5--v1" };
    if (ext_is(base, ".css") || ext_is(base, ".scss") || ext_is(base, ".sass")) return (RpcLangInfo){ "CSS", "css3" };
    if (ext_is(base, ".cpp") || ext_is(base, ".cc") || ext_is(base, ".cxx") ||
        ext_is(base, ".hpp") || ext_is(base, ".hh") || ext_is(base, ".hxx") ||
        ext_is(base, ".ino")) return (RpcLangInfo){ "C++", "c-plus-plus-logo" };
    if (ext_is(base, ".c") || ext_is(base, ".h")) return (RpcLangInfo){ "C", "c-programming" };
    if (ext_is(base, ".go")) return (RpcLangInfo){ "Go", "golang" };
    if (ext_is(base, ".rs")) return (RpcLangInfo){ "Rust", "rust" };
    if (ext_is(base, ".py") || ext_is(base, ".pyw")) return (RpcLangInfo){ "Python", "python--v1" };
    if (ext_is(base, ".js") || ext_is(base, ".mjs") || ext_is(base, ".cjs")) return (RpcLangInfo){ "JavaScript", "javascript--v1" };
    if (ext_is(base, ".ts") || ext_is(base, ".mts")) return (RpcLangInfo){ "TypeScript", "typescript" };
    if (ext_is(base, ".jsx")) return (RpcLangInfo){ "React JSX", "react-native" };
    if (ext_is(base, ".tsx")) return (RpcLangInfo){ "React TSX", "react-native" };
    if (ext_is(base, ".java")) return (RpcLangInfo){ "Java", "java-coffee-cup-logo" };
    if (ext_is(base, ".kt") || ext_is(base, ".kts")) return (RpcLangInfo){ "Kotlin", "kotlin" };
    if (ext_is(base, ".lua") || ext_is(base, ".rockspec")) return (RpcLangInfo){ "Lua", "lua-language" };
    if (ext_is(base, ".sh") || ext_is(base, ".bash") || ext_is(base, ".zsh") || ext_is(base, ".mksh")) return (RpcLangInfo){ "Shell", "bash" };
    if (ext_is(base, ".json")) return (RpcLangInfo){ "JSON", "json--v1" };
    if (ext_is(base, ".yaml") || ext_is(base, ".yml")) return (RpcLangInfo){ "YAML", "yaml-file" };
    if (ext_is(base, ".toml")) return (RpcLangInfo){ "TOML", "settings" };
    if (ext_is(base, ".xml") || ext_is(base, ".svg")) return (RpcLangInfo){ "XML", "xml-file" };
    if (ext_is(base, ".md") || ext_is(base, ".markdown")) return (RpcLangInfo){ "Markdown", "markdown" };
    if (ext_is(base, ".conf") || ext_is(base, ".ini") || ext_is(base, ".cfg")) return (RpcLangInfo){ "Config", "settings" };
    if (ext_is(base, ".sql")) return (RpcLangInfo){ "SQL", "sql" };
    if (ext_is(base, ".zig")) return (RpcLangInfo){ "Zig", "code-file" };
    if (ext_is(base, ".php")) return (RpcLangInfo){ "PHP", "php" };
    if (ext_is(base, ".rb")) return (RpcLangInfo){ "Ruby", "ruby-programming-language" };
    if (ext_is(base, ".cs")) return (RpcLangInfo){ "C#", "c-sharp-logo" };
    if (ext_is(base, ".asm") || ext_is(base, ".s") || ext_is(base, ".S")) return (RpcLangInfo){ "Assembly", "source-code" };
    return (RpcLangInfo){ "Text", "txt" };
}

static void rpc_build_presence(char *details, size_t dsz, char *state, size_t ssz,
                               char *icon_url, size_t isz, char *large_text, size_t lsz) {
    if (E.num_buffers <= 0 || E.cur_buf < 0 || E.cur_buf >= E.num_buffers) {
        snprintf(details, dsz, "Idle");
        snprintf(state, ssz, "cti editor");
        snprintf(icon_url, isz, "%ssleep.png", RPC_ICON_BASE);
        snprintf(large_text, lsz, "cti editor");
        return;
    }
    Buffer *b = &E.buffers[E.cur_buf];
    const char *fn = b->filename;
    if (!fn || !fn[0] || fn[0] == '[') {
        snprintf(details, dsz, "Idle");
        snprintf(state, ssz, "cti editor");
        snprintf(icon_url, isz, "%ssleep.png", RPC_ICON_BASE);
        snprintf(large_text, lsz, "cti editor");
        return;
    }
    const char *base = strrchr(fn, '/');
    base = base ? base + 1 : fn;
    RpcLangInfo info = detect_lang_info(base);
    snprintf(details, dsz, "Editing %s", base);
    snprintf(state, ssz, "%s | %d lines", info.label, b->num_lines);
    snprintf(icon_url, isz, "%s%s.png", RPC_ICON_BASE, info.icon);
    snprintf(large_text, lsz, "%s - cti", info.label);
}

static int g_rpc_atexit_set = 0;

void discord_rpc_init(void) {
    if (g_rpc_start_ts == 0) g_rpc_start_ts = time(NULL);
    if (!g_rpc_atexit_set) {
        atexit(discord_rpc_shutdown);
        g_rpc_atexit_set = 1;
    }
    g_rpc_last_try = 0;
    g_rpc_last_send = 0;
    if (E.cfg.discord_rpc && E.cfg.discord_client_id[0]) {
        rpc_connect();
    }
}

void discord_rpc_poll(void) {
    if (!E.cfg.discord_rpc || !E.cfg.discord_client_id[0]) {
        if (g_rpc_fd >= 0) rpc_close();
        return;
    }
    time_t now = time(NULL);
    if (g_rpc_fd < 0) {
        if (now - g_rpc_last_try < 5) return;
        g_rpc_last_try = now;
        rpc_connect();
        return;
    }
    rpc_drain_incoming();
    if (g_rpc_fd < 0 || !g_rpc_ready) return;

    char details[160], state[160], icon_url[256], large_text[96];
    rpc_build_presence(details, sizeof(details), state, sizeof(state),
                       icon_url, sizeof(icon_url), large_text, sizeof(large_text));

    int changed = (strcmp(details, g_last_details) != 0 || strcmp(state, g_last_state) != 0);
    if (!changed && (now - g_rpc_last_send) < 15) return;

    char edetails[320], estate[320], elarge_text[192], payload[1536];
    rpc_json_escape(details, edetails, sizeof(edetails));
    rpc_json_escape(state, estate, sizeof(estate));
    rpc_json_escape(large_text, elarge_text, sizeof(elarge_text));

    snprintf(payload, sizeof(payload),
             "{\"cmd\":\"SET_ACTIVITY\",\"args\":{\"pid\":%d,"
             "\"activity\":{\"details\":\"%s\",\"state\":\"%s\","
             "\"timestamps\":{\"start\":%lld},"
             "\"assets\":{\"large_image\":\"%s\",\"large_text\":\"%s\"},"
             "\"buttons\":[{\"label\":\"CTI\",\"url\":\"https://github.com/netanyahy/cti\"}]}},"
             "\"nonce\":\"%u\"}",
             (int)getpid(), edetails, estate,
             (long long)g_rpc_start_ts, icon_url, elarge_text, g_rpc_nonce++);

    if (rpc_send_packet(RPC_OP_FRAME, payload) < 0) {
        rpc_close();
        return;
    }
    strncpy(g_last_details, details, sizeof(g_last_details) - 1);
    g_last_details[sizeof(g_last_details) - 1] = '\0';
    strncpy(g_last_state, state, sizeof(g_last_state) - 1);
    g_last_state[sizeof(g_last_state) - 1] = '\0';
    g_rpc_last_send = now;
}

void discord_rpc_shutdown(void) {
    if (g_rpc_fd >= 0 && g_rpc_ready) {
        char payload[128];
        snprintf(payload, sizeof(payload),
                 "{\"cmd\":\"SET_ACTIVITY\",\"args\":{\"pid\":%d,\"activity\":null},\"nonce\":\"%u\"}",
                 (int)getpid(), g_rpc_nonce++);
        (void)rpc_send_packet(RPC_OP_FRAME, payload);
        (void)rpc_send_packet(RPC_OP_CLOSE, "{}");
        struct timespec ts = { 0, 20 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }
    rpc_close();
}
