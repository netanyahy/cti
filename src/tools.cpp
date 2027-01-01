#include "state.h"

#include <ctype.h>
#include <dirent.h>
#include <fcntl.h>
#include <errno.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static void osc52_copy(const char *s, size_t len) {
    if (!s || len == 0 || len > 131072) return;
    static const char b64[] =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    Abuf ab = {NULL, 0, 0};
    ab_append_str(&ab, "\x1b]52;c;");
    size_t i = 0;
    while (i < len) {
        size_t nbytes = len - i;
        if (nbytes > 3) nbytes = 3;
        unsigned int a = (unsigned char)s[i++];
        unsigned int b = (nbytes > 1) ? (unsigned char)s[i++] : 0;
        unsigned int c = (nbytes > 2) ? (unsigned char)s[i++] : 0;
        unsigned int triple = (a << 16) | (b << 8) | c;
        char out[4];
        out[0] = b64[(triple >> 18) & 0x3F];
        out[1] = b64[(triple >> 12) & 0x3F];
        out[2] = (nbytes > 1) ? b64[(triple >> 6) & 0x3F] : '=';
        out[3] = (nbytes > 2) ? b64[triple & 0x3F] : '=';
        ab_append(&ab, out, 4);
    }
    ab_append_str(&ab, "\x07");
    ssize_t unused = write(STDOUT_FILENO, ab.b, (size_t)ab.len);
    (void)unused;
    ab_free(&ab);
}

void tools_clipboard_copy(const char *s, size_t len) {
    if (!s || len == 0) return;

    /* OSC 52 works directly through modern terminals (foot, kitty, alacritty, etc.),
     * including under sudo or ssh where WAYLAND_DISPLAY/DISPLAY are stripped. */
    osc52_copy(s, len);

    int has_wl = (getenv("WAYLAND_DISPLAY") != NULL);
    int has_x11 = (getenv("DISPLAY") != NULL);
    if (!has_wl && !has_x11) return;

    int pfd[2];
    if (pipe(pfd) != 0) return;

    pid_t pid1 = fork();
    if (pid1 < 0) {
        close(pfd[0]);
        close(pfd[1]);
        return;
    }
    if (pid1 == 0) {
        pid_t pid2 = fork();
        if (pid2 == 0) {
            close(pfd[1]);
            dup2(pfd[0], STDIN_FILENO);
            close(pfd[0]);
            int devnull = open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                dup2(devnull, STDOUT_FILENO);
                dup2(devnull, STDERR_FILENO);
                close(devnull);
            }
            if (has_wl) {
                execlp("wl-copy", "wl-copy", (char *)NULL);
            }
            if (has_x11) {
                execlp("xclip", "xclip", "-selection", "clipboard", (char *)NULL);
                execlp("xsel", "xsel", "--clipboard", "--input", (char *)NULL);
            }
            _exit(127);
        }
        _exit(0);
    }

    close(pfd[0]);
    signal(SIGPIPE, SIG_IGN);
    size_t off = 0;
    while (off < len) {
        ssize_t n = write(pfd[1], s + off, len - off);
        if (n <= 0) break;
        off += (size_t)n;
    }
    close(pfd[1]);
    waitpid(pid1, NULL, 0);
}

char *tools_clipboard_paste(void) {
    int has_wl = (getenv("WAYLAND_DISPLAY") != NULL);
    int has_x11 = (getenv("DISPLAY") != NULL);
    if (!has_wl && !has_x11) return NULL;

    int pfd[2];
    if (pipe(pfd) != 0) return NULL;

    pid_t pid = fork();
    if (pid < 0) {
        close(pfd[0]);
        close(pfd[1]);
        return NULL;
    }
    if (pid == 0) {
        close(pfd[0]);
        dup2(pfd[1], STDOUT_FILENO);
        close(pfd[1]);
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            dup2(devnull, STDERR_FILENO);
            close(devnull);
        }
        if (has_wl) {
            execlp("wl-paste", "wl-paste", "--no-newline", (char *)NULL);
        }
        if (has_x11) {
            execlp("xclip", "xclip", "-o", "-selection", "clipboard", (char *)NULL);
            execlp("xsel", "xsel", "--clipboard", "--output", (char *)NULL);
        }
        _exit(127);
    }

    close(pfd[1]);
    Abuf ab = {NULL, 0, 0};
    char buf[4096];
    ssize_t n;
    while ((n = read(pfd[0], buf, sizeof(buf))) > 0) {
        if (ab.len + n > 2 * 1024 * 1024) break;
        ab_append(&ab, buf, (int)n);
    }
    close(pfd[0]);
    int st = 0;
    waitpid(pid, &st, 0);
    if (!WIFEXITED(st) || WEXITSTATUS(st) != 0 || ab.len == 0) {
        ab_free(&ab);
        return NULL;
    }
    ab_append(&ab, "\0", 1);
    return ab.b;
}

void tools_clear_output(const char *title) {
    E.output_len = 0;
    snprintf(E.output_title, sizeof(E.output_title), "%s",
             (title && title[0]) ? title : "Output");
}

void tools_append_output(const char *line) {
    if (!line) return;
    if (E.output_len >= MAX_OUTPUT_LINES) {
        memmove(E.output_lines[0], E.output_lines[1],
                (size_t)(MAX_OUTPUT_LINES - 1) * sizeof(E.output_lines[0]));
        E.output_len = MAX_OUTPUT_LINES - 1;
    }
    snprintf(E.output_lines[E.output_len++], sizeof(E.output_lines[0]), "%s", line);
}

void tools_toggle_output(void) {
    E.output_visible = !E.output_visible;
}

static int ends_with(const char *s, const char *suf) {
    size_t sl = strlen(s), sufl = strlen(suf);
    return sl >= sufl && strcmp(s + sl - sufl, suf) == 0;
}

void tools_run_current(void) {
    Buffer *b = &E.buffers[E.cur_buf];
    if (!b->filename || b->readonly) {
        editor_set_status("Open/save a runnable file first");
        return;
    }
    if (b->dirty) buf_save(b, NULL);

    char cmd[2048] = {0};
    const char *fn = b->filename;

    if (ends_with(fn, ".c")) {
        snprintf(cmd, sizeof(cmd),
                 "clang -Wall -Wextra -O2 '%s' -o /tmp/cti_run 2>&1 && /tmp/cti_run 2>&1", fn);
    } else if (ends_with(fn, ".cpp") || ends_with(fn, ".cc")) {
        snprintf(cmd, sizeof(cmd),
                 "clang++ -Wall -Wextra -O2 '%s' -o /tmp/cti_run 2>&1 && /tmp/cti_run 2>&1", fn);
    } else if (ends_with(fn, ".py")) {
        snprintf(cmd, sizeof(cmd), "python3 '%s' 2>&1", fn);
    } else if (ends_with(fn, ".java")) {
        char dir[1024], cls[256];
        snprintf(dir, sizeof(dir), "%s", fn);
        char *sl = strrchr(dir, '/');
        if (sl) {
            *sl = '\0';
            snprintf(cls, sizeof(cls), "%s", sl + 1);
        } else {
            snprintf(dir, sizeof(dir), ".");
            snprintf(cls, sizeof(cls), "%s", fn);
        }
        char *dot = strrchr(cls, '.');
        if (dot) *dot = '\0';
        snprintf(cmd, sizeof(cmd),
                 "javac '%s' 2>&1 && java -cp '%s' '%s' 2>&1", fn, dir, cls);
    } else if (ends_with(fn, ".sh") || ends_with(fn, ".mksh")) {
        snprintf(cmd, sizeof(cmd), "sh '%s' 2>&1", fn);
    } else if (ends_with(fn, ".js")) {
        snprintf(cmd, sizeof(cmd), "node '%s' 2>&1", fn);
    } else if (ends_with(fn, ".lua")) {
        snprintf(cmd, sizeof(cmd),
                 "if command -v lua >/dev/null 2>&1; then lua '%s' 2>&1; "
                 "elif command -v luajit >/dev/null 2>&1; then luajit '%s' 2>&1; "
                 "else echo 'lua or luajit not found in PATH' >&2; exit 127; fi",
                 fn, fn);
    } else if (ends_with(fn, "Makefile") || ends_with(fn, "makefile")) {
        snprintf(cmd, sizeof(cmd), "make -C '%s' 2>&1", E.root_dir);
    } else {
        editor_set_status("No runner configured for %s", fn);
        return;
    }

    tools_clear_output("Run");
    E.output_visible = 1;
    int master;
    pid_t pid = term_fork_pty(&master);
    if (pid < 0) {
        tools_append_output(strerror(errno));
        return;
    }
    if (pid == 0) {
        signal(SIGPIPE, SIG_DFL);
        setenv("NO_COLOR", "1", 0); // Keep compiler diagnostics readable in the drawer.
        execl("/bin/sh", "sh", "-c", cmd, (char *)nullptr);
        _exit(127);
    }

    // Relay keystrokes to the child's terminal. Its line discipline handles
    // echo, backspace, EOF and Ctrl+C without interrupting the editor.
    printf("\033[?1006l\033[?1000l\033[0m\033[2J\033[H\033[?25h");
    fflush(stdout);
    int flags = fcntl(master, F_GETFL);
    fcntl(master, F_SETFL, flags | O_NONBLOCK);
    char input[4096], output[8192];
    size_t pos = 0, pending = 0;
    std::string line;
    for (;;) {
        pollfd fds[] = {
            {master, (short)(POLLIN | (pending ? POLLOUT : 0)), 0},
            {pending ? -1 : STDIN_FILENO, POLLIN, 0}
        };
        if (poll(fds, 2, -1) < 0) {
            if (errno != EINTR) break;
            struct winsize ws;
            if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0)
                ioctl(master, TIOCSWINSZ, &ws);
            continue;
        }
        if (fds[0].revents & (POLLIN | POLLHUP | POLLERR)) {
            ssize_t n = read(master, output, sizeof(output));
            if (n < 0 && (errno == EINTR || errno == EAGAIN)) continue;
            if (n <= 0) break;
            fwrite(output, 1, (size_t)n, stdout);
            fflush(stdout);
            for (ssize_t i = 0; i < n; ++i) {
                char c = output[i];
                if (c == '\n') {
                    tools_append_output(line.c_str());
                    line.clear();
                } else if (c != '\r') {
                    if (line.size() == sizeof(E.output_lines[0]) - 1) {
                        tools_append_output(line.c_str());
                        line.clear();
                    }
                    line += c;
                }
            }
        }
        if (fds[1].revents & (POLLHUP | POLLERR)) break;
        if (fds[1].revents & POLLIN) {
            ssize_t n = read(STDIN_FILENO, input, sizeof(input));
            if (n <= 0) continue;
            pos = 0;
            pending = (size_t)n;
        }
        if (pending && (fds[0].revents & POLLOUT)) {
            ssize_t n = write(master, input + pos, pending);
            if (n < 0 && (errno == EINTR || errno == EAGAIN)) continue;
            if (n <= 0) break;
            pos += (size_t)n;
            pending -= (size_t)n;
        }
    }
    close(master);
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    int rc = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
    printf("\033[0m\033[2J\033[H");
    if (E.cfg.mouse_enabled) printf("\033[?1000h\033[?1006h");
    fflush(stdout);
    term_update_size();
    if (!line.empty()) tools_append_output(line.c_str());
    if (!E.output_len) tools_append_output("(no output)");
    char foot[128];
    snprintf(foot, sizeof(foot), "--- exited with status %d ---", rc);
    tools_append_output(foot);
    editor_set_status("Finished running %s (exit %d)", fn, rc);
}

void tools_spawn_shell(void) {
    const char *sh = getenv("SHELL");
    if (!sh || !sh[0]) sh = "/bin/sh";

    term_disable_raw();
    int rc = system(sh);
    (void)rc;
    term_enable_raw();
    term_update_size();
    tree_refresh();
    tools_refresh_git_branch();
    editor_set_status("Returned from shell");
}

static void grep_walk(const char *dir, const char *query, Abuf *out, int *matches) {
    if (*matches >= 300) return;
    DIR *d = opendir(dir);
    if (!d) return;

    struct dirent *ent;
    while ((ent = readdir(d)) != NULL && *matches < 300) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        if (strcmp(ent->d_name, ".git") == 0 || strcmp(ent->d_name, "node_modules") == 0) continue;

        char full[2048];
        snprintf(full, sizeof(full), "%s/%s", dir, ent->d_name);

        struct stat st;
        if (stat(full, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            grep_walk(full, query, out, matches);
            continue;
        }
        if (st.st_size > 1024 * 1024) continue; /* skip >1MB files */

        FILE *f = fopen(full, "rb");
        if (!f) continue;

        char line[512];
        int lno = 0;
        while (fgets(line, sizeof(line), f)) {
            lno++;
            if (memchr(line, '\0', strlen(line)) == NULL) continue;
            if (strstr(line, query)) {
                size_t l = strlen(line);
                while (l > 0 && (line[l - 1] == '\n' || line[l - 1] == '\r')) line[--l] = '\0';
                ab_append_fmt(out, "%s:%d: %s\n", full, lno, line);
                (*matches)++;
                if (*matches >= 300) break;
            }
        }
        fclose(f);
    }
    closedir(d);
}

void tools_grep(const char *query) {
    if (!query || !query[0]) {
        editor_set_status("Usage: :grep <pattern>");
        return;
    }

    Abuf out = {NULL, 0, 0};
    int matches = 0;
    ab_append_fmt(&out, "# Grep results for '%s' (press Enter or gf on a line to jump)\n\n", query);
    grep_walk(E.root_dir, query, &out, &matches);
    if (matches == 0) ab_append_str(&out, "No matches found.\n");

    buf_open_scratch("[Grep]", out.b ? out.b : "", 0);
    ab_free(&out);
    editor_set_status("Found %d match(es) for '%s'", matches, query);
}

void tools_jump_grep_line(Buffer *b) {
    if (!b || b->cy < 0 || b->cy >= b->num_lines) return;
    Line *ln = &b->lines[b->cy];
    if (!ln->chars || ln->size == 0) return;

    /* Parse "path:line: ..." */
    char tmp[1024];
    snprintf(tmp, sizeof(tmp), "%s", ln->chars);
    char *c1 = strchr(tmp, ':');
    if (!c1) return;
    *c1 = '\0';
    int line_num = atoi(c1 + 1);
    if (line_num <= 0) return;

    struct stat st;
    if (stat(tmp, &st) == 0 && S_ISREG(st.st_mode)) {
        if (buf_open(tmp) >= 0) {
            Buffer *nb = &E.buffers[E.cur_buf];
            if (line_num > nb->num_lines) line_num = nb->num_lines;
            nb->cy = line_num - 1;
            nb->cx = 0;
            E.focus = FOCUS_EDITOR;
        }
    }
}

static void collect_files(const char *dir, const char *prefix,
                          char files[][512], int *count, int max_files) {
    if (*count >= max_files) return;
    DIR *d = opendir(dir);
    if (!d) return;

    struct dirent *ent;
    while ((ent = readdir(d)) != NULL && *count < max_files) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        if (strcmp(ent->d_name, ".git") == 0) continue;
        if (!E.cfg.show_hidden && ent->d_name[0] == '.') continue;

        char full[2048], rel[512];
        snprintf(full, sizeof(full), "%s/%s", dir, ent->d_name);
        if (prefix[0]) {
            snprintf(rel, sizeof(rel), "%s/%s", prefix, ent->d_name);
        } else {
            snprintf(rel, sizeof(rel), "%s", ent->d_name);
        }

        struct stat st;
        if (stat(full, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            collect_files(full, rel, files, count, max_files);
        } else {
            snprintf(files[*count], 512, "%s", rel);
            (*count)++;
        }
    }
    closedir(d);
}

static int ci_contains(const char *hay, const char *needle) {
    if (!needle[0]) return 1;
    size_t nl = strlen(needle);
    for (const char *p = hay; *p; p++) {
        size_t i = 0;
        while (i < nl && p[i] &&
               tolower((unsigned char)p[i]) == tolower((unsigned char)needle[i])) {
            i++;
        }
        if (i == nl) return 1;
    }
    return 0;
}

void tools_fuzzy_find(void) {
    char (*files)[512] = static_cast<char (*)[512]>(malloc(512 * 512));
    if (!files) return;
    int fcount = 0;
    collect_files(E.root_dir, "", files, &fcount, 512);

    char query[128] = {0};
    int qlen = 0;
    int sel = 0;

    while (1) {
        int matches[512];
        int mcount = 0;
        for (int i = 0; i < fcount; i++) {
            if (ci_contains(files[i], query)) matches[mcount++] = i;
        }
        if (sel >= mcount) sel = mcount > 0 ? mcount - 1 : 0;

        if (mcount > 0) {
            editor_set_status("Find [%d/%d]: %s  ->  %s",
                              sel + 1, mcount, query, files[matches[sel]]);
        } else {
            editor_set_status("Find [0/%d]: %s  (no match)", fcount, query);
        }
        ui_render();

        int ulen = 0;
        char ubuf[5];
        int key = term_read_key(&ulen, ubuf);
        if (key == KEY_NULL) continue;

        if (key == KEY_ESC) {
            E.status_msg[0] = '\0';
            break;
        }
        if (key == KEY_ENTER) {
            E.status_msg[0] = '\0';
            if (mcount > 0) {
                char full[2048];
                snprintf(full, sizeof(full), "%s/%s", E.root_dir, files[matches[sel]]);
                buf_open(full);
                E.focus = FOCUS_EDITOR;
            }
            break;
        }
        if (key == KEY_ARROW_DOWN || key == KEY_TAB || key == CTRL_KEY('n')) {
            if (mcount > 0) sel = (sel + 1) % mcount;
        } else if (key == KEY_ARROW_UP || key == KEY_SHIFT_TAB || key == CTRL_KEY('p')) {
            if (mcount > 0) sel = (sel - 1 + mcount) % mcount;
        } else if (key == KEY_BACKSPACE || key == CTRL_KEY('h')) {
            if (qlen > 0) {
                qlen = utf8_prev_idx(query, qlen);
                query[qlen] = '\0';
                sel = 0;
            }
        } else if (ulen > 0 && (unsigned char)ubuf[0] >= 32 && key < 1000) {
            if (qlen + ulen < (int)sizeof(query) - 1) {
                memcpy(query + qlen, ubuf, (size_t)ulen);
                qlen += ulen;
                query[qlen] = '\0';
                sel = 0;
            }
        }
    }
    free(files);
}

// Read only small regular files. Never block on a FIFO named .git or HEAD.
static bool git_read_line(const std::string &path, std::string &line) {
    int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) return false;
    struct stat st;
    char data[4096];
    ssize_t n = (fstat(fd, &st) == 0 && S_ISREG(st.st_mode))
        ? read(fd, data, sizeof(data)) : -1;
    close(fd);
    if (n <= 0 || n == (ssize_t)sizeof(data)) return false;
    line.assign(data, (size_t)n);
    while (!line.empty() && (line.back() == '\n' || line.back() == '\r')) line.pop_back();
    for (unsigned char c : line) if (c < 32 || c == 127) return false;
    return !line.empty();
}

void tools_refresh_git_branch(void) {
    E.git_branch[0] = '\0';
    if (!E.cfg.git_branch) return;

    // tree_init resolves root_dir to an absolute path.
    std::string dir = E.root_dir;
    while (!dir.empty()) {
        std::string git = dir + "/.git";
        struct stat st;
        if (stat(git.c_str(), &st) == 0) {
            if (S_ISREG(st.st_mode)) {
                // Worktrees and submodules can point to an external git directory.
                std::string link;
                if (!git_read_line(git, link) || link.compare(0, 8, "gitdir: ") != 0) return;
                git = link.substr(8);
                if (git.empty()) return;
                if (git[0] != '/') git = dir + "/" + git;
            } else if (!S_ISDIR(st.st_mode)) return;

            std::string head;
            if (!git_read_line(git + "/HEAD", head)) return;
            constexpr char prefix[] = "ref: refs/heads/";
            if (head.compare(0, sizeof(prefix) - 1, prefix) == 0)
                snprintf(E.git_branch, sizeof(E.git_branch), "%s", head.c_str() + sizeof(prefix) - 1);
            else if ((head.size() == 40 || head.size() == 64) &&
                     head.find_first_not_of("0123456789abcdefABCDEF") == std::string::npos)
                strcpy(E.git_branch, "HEAD");
            return;
        }
        if (dir == "/") break;
        size_t slash = dir.rfind('/');
        if (slash == std::string::npos) break;
        dir.resize(slash ? slash : 1);
    }
}

void tools_git_status(void) {
    tools_refresh_git_branch();
    char cmd[2200];
    snprintf(cmd, sizeof(cmd),
             "git -C '%s' status -sb 2>&1; echo ''; git -C '%s' log -n 8 --oneline 2>&1",
             E.root_dir, E.root_dir);
    FILE *fp = popen(cmd, "r");
    Abuf out = {NULL, 0, 0};
    if (fp) {
        char buf[512];
        while (fgets(buf, sizeof(buf), fp)) ab_append_str(&out, buf);
        pclose(fp);
    }
    buf_open_scratch("[Git Status]", out.b ? out.b : "Not a git repository\n", 0);
    ab_free(&out);
}

void tools_git_diff(void) {
    char cmd[1500];
    snprintf(cmd, sizeof(cmd), "git -C '%s' diff 2>&1", E.root_dir);
    FILE *fp = popen(cmd, "r");
    Abuf out = {NULL, 0, 0};
    if (fp) {
        char buf[512];
        while (fgets(buf, sizeof(buf), fp)) ab_append_str(&out, buf);
        pclose(fp);
    }
    if (out.len == 0) ab_append_str(&out, "Working tree clean (no unstaged changes).\n");
    buf_open_scratch("[Git Diff]", out.b, 0);
    ab_free(&out);
}

typedef struct {
    int total_files;
    long total_lines;
    long total_bytes;
    int c_files, py_files, java_files, lua_files, sh_files, other_files;
    int todos;
} ProjectStats;

static void stats_walk(const char *dir, ProjectStats *st_out) {
    DIR *d = opendir(dir);
    if (!d) return;
    struct dirent *ent;
    while ((ent = readdir(d)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        if (strcmp(ent->d_name, ".git") == 0) continue;

        char full[2048];
        snprintf(full, sizeof(full), "%s/%s", dir, ent->d_name);
        struct stat st;
        if (stat(full, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            stats_walk(full, st_out);
            continue;
        }

        st_out->total_files++;
        st_out->total_bytes += (long)st.st_size;
        if (ends_with(ent->d_name, ".c") || ends_with(ent->d_name, ".h") ||
            ends_with(ent->d_name, ".cpp") || ends_with(ent->d_name, ".hpp"))
            st_out->c_files++;
        else if (ends_with(ent->d_name, ".py"))
            st_out->py_files++;
        else if (ends_with(ent->d_name, ".java"))
            st_out->java_files++;
        else if (ends_with(ent->d_name, ".lua"))
            st_out->lua_files++;
        else if (ends_with(ent->d_name, ".sh") || strcmp(ent->d_name, "Makefile") == 0)
            st_out->sh_files++;
        else
            st_out->other_files++;

        if (st.st_size <= 512 * 1024) {
            FILE *f = fopen(full, "r");
            if (f) {
                char line[512];
                while (fgets(line, sizeof(line), f)) {
                    st_out->total_lines++;
                    if (strstr(line, "TODO") || strstr(line, "FIXME")) st_out->todos++;
                }
                fclose(f);
            }
        }
    }
    closedir(d);
}

void tools_project_stats(void) {
    ProjectStats ps;
    memset(&ps, 0, sizeof(ps));
    stats_walk(E.root_dir, &ps);

    Abuf out = {NULL, 0, 0};
    ab_append_str(&out, "==============================================================\n");
    ab_append_str(&out, "                   cti Project Statistics\n");
    ab_append_str(&out, "==============================================================\n");
    ab_append_fmt(&out, "Root Directory : %s\n", E.root_dir);
    if (E.git_branch[0]) ab_append_fmt(&out, "Git Branch     : %s\n", E.git_branch);
    ab_append_fmt(&out, "Total Files    : %d\n", ps.total_files);
    ab_append_fmt(&out, "Total Lines    : %ld\n", ps.total_lines);
    ab_append_fmt(&out, "Total Size     : %.1f KB\n", ps.total_bytes / 1024.0);
    ab_append_fmt(&out, "TODO / FIXME   : %d\n\n", ps.todos);
    ab_append_str(&out, "Breakdown by language:\n");
    ab_append_fmt(&out, "  C / C++      : %d files\n", ps.c_files);
    ab_append_fmt(&out, "  Python       : %d files\n", ps.py_files);
    ab_append_fmt(&out, "  Java         : %d files\n", ps.java_files);
    ab_append_fmt(&out, "  Lua          : %d files\n", ps.lua_files);
    ab_append_fmt(&out, "  Shell / Make : %d files\n", ps.sh_files);
    ab_append_fmt(&out, "  Other / Docs : %d files\n", ps.other_files);

    buf_open_scratch("[Stats]", out.b, 0);
    ab_free(&out);
}

void tools_toggle_comment(Buffer *b, int start_row, int end_row) {
    if (!b || start_row < 0 || end_row >= b->num_lines) return;
    const char *cmt = "# ";
    if (b->syntax_id == SYN_C || b->syntax_id == SYN_JAVA || b->syntax_id == SYN_JS) {
        cmt = "// ";
    } else if (b->syntax_id == SYN_LUA) {
        cmt = "-- ";
    }
    int clen = (int)strlen(cmt);

    for (int r = start_row; r <= end_row; r++) {
        Line *ln = &b->lines[r];
        int i = 0;
        while (i < ln->size && (ln->chars[i] == ' ' || ln->chars[i] == '\t')) i++;
        if (i + clen <= ln->size && strncmp(ln->chars + i, cmt, (size_t)clen) == 0) {
            buf_raw_delete_at(b, r, i, clen);
        } else if (i + clen - 1 <= ln->size && strncmp(ln->chars + i, cmt, (size_t)(clen - 1)) == 0) {
            buf_raw_delete_at(b, r, i, clen - 1);
        } else {
            buf_raw_insert_at(b, r, i, cmt, clen);
        }
    }
}

void tools_duplicate_line(Buffer *b) {
    if (!b || b->cy < 0 || b->cy >= b->num_lines) return;
    Line *ln = &b->lines[b->cy];
    char *copy = static_cast<char *>(malloc((size_t)ln->size + 1));
    if (!copy) return;
    memcpy(copy, ln->chars, (size_t)ln->size);
    copy[ln->size] = '\0';

    int orig_ai = E.cfg.auto_indent;
    E.cfg.auto_indent = 0;
    b->cx = ln->size;
    buf_insert_newline(b);
    E.cfg.auto_indent = orig_ai;
    buf_insert_bytes(b, copy, (int)strlen(copy));
    free(copy);
}

void tools_move_lines(Buffer *b, int start_row, int end_row, int dir) {
    if (!b || start_row < 0 || end_row >= b->num_lines) return;
    if (dir < 0 && start_row == 0) return;
    if (dir > 0 && end_row >= b->num_lines - 1) return;

    if (dir < 0) {
        Line moved = b->lines[start_row - 1];
        memmove(&b->lines[start_row - 1], &b->lines[start_row],
                (size_t)(end_row - start_row + 1) * sizeof(Line));
        b->lines[end_row] = moved;
        b->cy--;
        b->vis_sy--;
    } else {
        Line moved = b->lines[end_row + 1];
        memmove(&b->lines[start_row + 1], &b->lines[start_row],
                (size_t)(end_row - start_row + 1) * sizeof(Line));
        b->lines[start_row] = moved;
        b->cy++;
        b->vis_sy++;
    }
    b->dirty++;
    syntax_invalidate_from(b, dir < 0 ? start_row - 1 : start_row);
}

void tools_toggle_bookmark(Buffer *b, int row) {
    if (!b || row < 0 || row >= b->num_lines) return;
    b->lines[row].bookmarked = !b->lines[row].bookmarked;
    editor_set_status("Bookmark %s on line %d",
                      b->lines[row].bookmarked ? "added" : "removed", row + 1);
}

void tools_next_bookmark(Buffer *b) {
    if (!b || b->num_lines == 0) return;
    for (int step = 1; step <= b->num_lines; step++) {
        int r = (b->cy + step) % b->num_lines;
        if (b->lines[r].bookmarked) {
            b->cy = r;
            b->cx = 0;
            editor_set_status("Jumped to bookmark at line %d", r + 1);
            return;
        }
    }
    editor_set_status("No bookmarks in buffer");
}

static void clear_diags(Buffer *b) {
    for (int i = 0; i < b->num_lines; i++) {
        line_set_diag(&b->lines[i], 0, NULL);
    }
}

void tools_lint_buffer(Buffer *b) {
    if (!b || !b->filename || b->readonly) return;
    clear_diags(b);

    char cmd[2048] = {0};
    int is_py = ends_with(b->filename, ".py");
    int is_c = ends_with(b->filename, ".c");
    int is_java = ends_with(b->filename, ".java");
    int is_lua = ends_with(b->filename, ".lua") || b->syntax_id == SYN_LUA;

    if (!is_py && !is_c && !is_java && !is_lua) return;

    if (is_py) {
        snprintf(cmd, sizeof(cmd),
                 "python3 -m py_compile '%s' 2>&1", b->filename);
    } else if (is_c) {
        int is_cpp = ends_with(b->filename, ".cpp") || ends_with(b->filename, ".cc") ||
                     ends_with(b->filename, ".hpp");
        snprintf(cmd, sizeof(cmd),
                 "%s -fsyntax-only -Wall -Wextra '%s' 2>&1",
                 is_cpp ? "clang++" : "clang", b->filename);
    } else if (is_java) {
        snprintf(cmd, sizeof(cmd),
                 "mkdir -p /tmp/cti_jlint && javac -d /tmp/cti_jlint '%s' 2>&1", b->filename);
    } else if (is_lua) {
        snprintf(cmd, sizeof(cmd),
                 "if command -v luacheck >/dev/null 2>&1; then luacheck --no-color --formatter plain '%s' 2>&1; "
                 "elif command -v luac >/dev/null 2>&1; then luac -p '%s' 2>&1; "
                 "elif command -v luajit >/dev/null 2>&1; then luajit -b '%s' /dev/null 2>&1; fi",
                 b->filename, b->filename, b->filename);
    }

    FILE *fp = popen(cmd, "r");
    if (!fp) return;

    int err_cnt = 0;
    char line[512];
    char first_err[128] = {0};

    while (fgets(line, sizeof(line), fp)) {
        size_t l = strlen(line);
        while (l > 0 && (line[l - 1] == '\n' || line[l - 1] == '\r')) line[--l] = '\0';

        int row = -1;
        int level = 2;
        const char *msg = line;

        if (is_py) {
            /* Match ", line N" from Python traceback/SyntaxError */
            char *lp = strstr(line, ", line ");
            if (lp) {
                row = atoi(lp + 7) - 1;
                msg = line;
            } else if (strstr(line, "Error:") || strstr(line, "SyntaxError") || strstr(line, "IndentationError")) {
                if (first_err[0]) {
                    snprintf(first_err, sizeof(first_err), "%s", line);
                } else {
                    snprintf(first_err, sizeof(first_err), "%s", line);
                }
            }
        } else if (is_c || is_java) {
            /* Match "file:line:..." */
            char *p = strchr(line, ':');
            if (p) {
                int lno = atoi(p + 1);
                if (lno > 0) {
                    row = lno - 1;
                    level = strstr(line, "warning:") ? 1 : 2;
                    char *m = strstr(line, "error:");
                    if (!m) m = strstr(line, "warning:");
                    if (m) msg = m;
                }
            }
        } else if (is_lua) {
            /* Match "file.lua:line: msg" (luac/luajit) or "file.lua:line:col: (W...) msg" (luacheck) */
            char *p = strstr(line, b->filename);
            if (p) {
                p += strlen(b->filename);
            } else {
                p = strstr(line, ".lua:");
                if (p) p += 4;
            }
            if (p && *p == ':') {
                int lno = atoi(p + 1);
                if (lno > 0) {
                    row = lno - 1;
                    level = strstr(line, "(W") ? 1 : 2;
                    char *c1 = strchr(p + 1, ':');
                    if (c1) {
                        char *m = c1 + 1;
                        /* Skip optional column number in luacheck output */
                        if (isdigit((unsigned char)*m)) {
                            char *c2 = strchr(m, ':');
                            if (c2) m = c2 + 1;
                        }
                        while (*m == ' ') m++;
                        if (*m) msg = m;
                    }
                }
            }
        }

        if (row >= b->num_lines && b->num_lines > 0) row = b->num_lines - 1;
        if (row >= 0 && row < b->num_lines) {
            line_set_diag(&b->lines[row], level, msg);
            if (!first_err[0]) snprintf(first_err, sizeof(first_err), "L%d: %s", row + 1, msg);
            err_cnt++;
        }
    }
    int rc = pclose(fp);

    if (err_cnt > 0) {
        editor_set_status("Lint (%d): %s", err_cnt, first_err);
    } else if (rc != 0 && first_err[0]) {
        editor_set_status("Lint error: %s", first_err);
    }
}

void tools_next_diag(Buffer *b, int dir) {
    if (!b || b->num_lines == 0) return;
    for (int step = 1; step <= b->num_lines; step++) {
        int r = (b->cy + step * dir + b->num_lines * 2) % b->num_lines;
        if (b->lines[r].diag_level > 0) {
            b->cy = r;
            b->cx = 0;
            editor_set_status("L%d: %s", r + 1, b->lines[r].diag_msg);
            return;
        }
    }
    editor_set_status("No diagnostics in buffer");
}

void tools_format_buffer(Buffer *b) {
    if (!b || !b->filename || b->readonly) {
        editor_set_status("Save file first before formatting");
        return;
    }
    if (b->dirty) buf_save(b, NULL);

    char cmd[2048] = {0};
    if (ends_with(b->filename, ".py")) {
        snprintf(cmd, sizeof(cmd),
                 "if command -v ruff >/dev/null 2>&1; then ruff format -q '%s'; "
                 "elif command -v black >/dev/null 2>&1; then black -q '%s'; else exit 2; fi",
                 b->filename, b->filename);
    } else if (ends_with(b->filename, ".c") || ends_with(b->filename, ".h") ||
               ends_with(b->filename, ".cpp") || ends_with(b->filename, ".java")) {
        snprintf(cmd, sizeof(cmd),
                 "if command -v clang-format >/dev/null 2>&1; then clang-format -i '%s'; else exit 2; fi",
                 b->filename);
    } else if (ends_with(b->filename, ".lua") || b->syntax_id == SYN_LUA) {
        snprintf(cmd, sizeof(cmd),
                 "if command -v stylua >/dev/null 2>&1; then stylua '%s'; "
                 "elif command -v lua-format >/dev/null 2>&1; then lua-format -i '%s'; else exit 2; fi",
                 b->filename, b->filename);
    } else {
        editor_set_status("No formatter for %s", b->filename);
        return;
    }

    int rc = system(cmd) >> 8;
    if (rc == 0) {
        int cy = b->cy, cx = b->cx;
        char *fn = strdup(b->filename);
        buf_close(E.cur_buf, 1);
        buf_open(fn);
        free(fn);
        Buffer *nb = &E.buffers[E.cur_buf];
        if (cy < nb->num_lines) nb->cy = cy;
        if (cx <= nb->lines[nb->cy].size) nb->cx = cx;
        editor_set_status("Formatted %s", nb->filename);
    } else {
        /* Fallback: strip trailing whitespace */
        int fixed = 0;
        for (int r = 0; r < b->num_lines; r++) {
            Line *ln = &b->lines[r];
            int orig = ln->size;
            while (ln->size > 0 && (ln->chars[ln->size - 1] == ' ' || ln->chars[ln->size - 1] == '\t')) {
                ln->size--;
            }
            if (ln->size != orig) {
                ln->chars[ln->size] = '\0';
                syntax_invalidate_from(b, r);
                fixed++;
            }
        }
        if (fixed > 0) b->dirty++;
        editor_set_status("Cleaned trailing spaces on %d line(s)", fixed);
    }
}
