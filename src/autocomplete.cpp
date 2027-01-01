#include "state.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    const char *word;
    const char *kind;
} AcEntry;

typedef struct {
    const char *key;
    const char *type;
    const char *def;
    const char *values;
    const char *desc;
} ConfOptDoc;

static const ConfOptDoc CONF_OPTS[] = {
    {"theme", "enum", "charcoal",
     "charcoal | obsidian | transparent | catppuccin | tokyonight | nord | light",
     "Color theme (transparent uses terminal background)"},
    {"show_tabs", "bool", "true", "true | false",
     "Show top bufferline tab bar"},
    {"statusline", "bool", "true", "true | false",
     "Show bottom mode/file/git status bar"},
    {"line_numbers", "bool", "true", "true | false",
     "Show line numbers in the left gutter"},
    {"relative_numbers", "bool", "false", "true | false",
     "Hybrid relative line numbers (distance from cursor)"},
    {"cursorline", "color", "true",
     "true | false | blue | white | orange | red | green | yellow | purple | cyan | pink | gray | #RRGGBB",
     "Global accent & cursor line color (applies to line, top/bottom bars, borders)"},
    {"colorcolumn", "int", "0", "0 (off) or 1..300",
     "Vertical column guide (0 disables)"},
    {"nerd_icons", "bool", "true", "true | false",
     "Use Nerd Font file/folder icons in explorer"},
    {"tab_size", "int", "4", "1..16",
     "Number of spaces per tab stop"},
    {"expand_tab", "bool", "true", "true | false",
     "Insert spaces instead of literal tab characters"},
    {"auto_indent", "bool", "true", "true | false",
     "Copy indentation from previous line on Enter"},
    {"auto_pairs", "bool", "true", "true | false",
     "Auto-close (), [], {}, \"\", '' pairs"},
    {"highlight_current_word", "bool", "true", "true | false",
     "Highlight all occurrences of word under cursor"},
    {"trailing_whitespace", "bool", "true", "true | false",
     "Highlight trailing spaces and tabs at line ends"},
    {"trim_on_save", "bool", "false", "true | false",
     "Strip trailing whitespace automatically on :w"},
    {"scrolloff", "int", "0", "0..20",
     "Minimum context lines kept above/below cursor"},
    {"mouse", "bool", "true", "true | false",
     "Enable mouse clicks and scroll wheel"},
    {"russian_keymap", "bool", "false", "true | false",
     "Map Cyrillic keys in Normal/Command mode"},
    {"ignore_case", "bool", "true", "true | false",
     "Case-insensitive / search and :%s replace"},
    {"smart_case", "bool", "true", "true | false",
     "Case-sensitive search if pattern has uppercase"},
    {"hl_search", "bool", "true", "true | false",
     "Highlight all search matches on screen"},
    {"undo_levels", "int", "500", "10..10000",
     "Maximum undo/redo history depth"},
    {"persistent_undo", "bool", "false", "true | false",
     "Save undo/redo history and cursor position across sessions (~/.local/state/cti/undo)"},
    {"confirm_quit", "bool", "true", "true | false",
     "Require :q! when closing unsaved buffers"},
    {"sidebar_open", "bool", "true", "true | false",
     "Open file explorer sidebar on startup"},
    {"sidebar_width", "int", "28", "16..60",
     "File explorer sidebar width in columns"},
    {"sidebar_side", "enum", "left", "left | right",
     "Side of screen for the file explorer"},
    {"show_hidden", "bool", "false", "true | false",
     "Show hidden dotfiles in file explorer"},
    {"output_height", "int", "8", "4..30",
     "Height of bottom code-runner output drawer"},
    {"auto_complete", "bool", "true", "true | false",
     "Automatically show completion popup while typing"},
    {"autocomplete_min_chars", "int", "2", "1..6",
     "Minimum typed chars before auto-popup opens"},
    {"auto_lint", "bool", "false", "true | false",
     "Run syntax/linter check automatically on save"},
    {"lsp_enabled", "bool", "true", "true | false",
     "Enable built-in asynchronous LSP client"},
    {"lsp_auto_hover", "bool", "false", "true | false",
     "Auto-display LSP hover info"},
    {"git_branch", "bool", "true", "true | false",
     "Show current Git branch in statusline"},
    {"plugin", "list", "python, c, java, lua",
     "python | c | java | lua | web | git-extras | user/repo",
     "Enable built-in language pack or GitHub plugin"},
    {NULL, NULL, NULL, NULL, NULL}
};

static const char *CONF_THEMES[] = {
    "charcoal", "obsidian", "transparent", "catppuccin",
    "tokyonight", "nord", "light", NULL
};

static const char *CONF_PLUGINS[] = {
    "python", "c", "java", "lua", "web", "git-extras", NULL
};

static const char *CONF_CURSORLINE_VALS[] = {
    "true", "false", "blue", "white", "orange", "red", "green",
    "yellow", "purple", "cyan", "pink", "gray",
    "#3b82f6", "#f97316", "#ffffff", NULL
};

static const char *CONF_GENERIC_VALS[] = {
    "true", "false", "yes", "no", "on", "off", "auto", "none", NULL
};

static const AcEntry PY_ENTRIES[] = {
    {"print()", "fn"}, {"input()", "fn"}, {"len()", "fn"}, {"range()", "fn"},
    {"enumerate()", "fn"}, {"zip()", "fn"}, {"isinstance()", "fn"},
    {"open()", "fn"}, {"sorted()", "fn"}, {"reversed()", "fn"},
    {"sum()", "fn"}, {"min()", "fn"}, {"max()", "fn"}, {"any()", "fn"},
    {"all()", "fn"}, {"abs()", "fn"}, {"round()", "fn"}, {"type()", "fn"},
    {"super()", "fn"}, {"str()", "type"}, {"int()", "type"},
    {"float()", "type"}, {"bool()", "type"}, {"list()", "type"},
    {"dict()", "type"}, {"set()", "type"}, {"tuple()", "type"},
    {"bytes()", "type"}, {"def ", "kw"}, {"class ", "kw"},
    {"import ", "kw"}, {"from ", "kw"}, {"return ", "kw"},
    {"async def ", "kw"}, {"await ", "kw"}, {"with ", "kw"},
    {"lambda ", "kw"}, {"yield ", "kw"}, {"raise ", "kw"},
    {"elif ", "kw"}, {"except ", "kw"}, {"finally:", "kw"},
    {"True", "const"}, {"False", "const"}, {"None", "const"},
    {"Exception", "exc"}, {"ValueError", "exc"}, {"TypeError", "exc"},
    {"KeyError", "exc"}, {"IndexError", "exc"},
    {"if __name__ == \"__main__\":", "snip"},
    {NULL, NULL}
};

static const AcEntry C_ENTRIES[] = {
    /* C++ & C headers */
    {"#include <iostream>", "inc"}, {"#include <string>", "inc"},
    {"#include <vector>", "inc"}, {"#include <algorithm>", "inc"},
    {"#include <cmath>", "inc"}, {"#include <cstdlib>", "inc"},
    {"#include <ctime>", "inc"}, {"#include <fstream>", "inc"},
    {"#include <sstream>", "inc"}, {"#include <iomanip>", "inc"},
    {"#include <map>", "inc"}, {"#include <unordered_map>", "inc"},
    {"#include <set>", "inc"}, {"#include <unordered_set>", "inc"},
    {"#include <array>", "inc"}, {"#include <queue>", "inc"},
    {"#include <stack>", "inc"}, {"#include <deque>", "inc"},
    {"#include <list>", "inc"}, {"#include <memory>", "inc"},
    {"#include <utility>", "inc"}, {"#include <functional>", "inc"},
    {"#include <numeric>", "inc"}, {"#include <limits>", "inc"},
    {"#include <thread>", "inc"}, {"#include <chrono>", "inc"},
    {"#include <cstdint>", "inc"}, {"#include <cstdio>", "inc"},
    {"#include <cstring>", "inc"}, {"#include <cctype>", "inc"},
    {"#include <cassert>", "inc"}, {"#include <filesystem>", "inc"},
    {"#include <Arduino.h>", "inc"}, {"#include <Wire.h>", "inc"},
    {"#include <LiquidCrystal_I2C.h>", "inc"}, {"#include <WiFi.h>", "inc"},
    {"#include <stdio.h>", "inc"}, {"#include <stdlib.h>", "inc"},
    {"#include <string.h>", "inc"}, {"#define ", "pre"},
    {"#pragma once", "pre"}, {"#ifdef ", "pre"}, {"#ifndef ", "pre"}, {"#endif", "pre"},
    /* C++ keywords */
    {"using namespace std;", "snip"}, {"using ", "kw"}, {"namespace ", "kw"},
    {"class ", "kw"}, {"struct ", "kw"}, {"enum ", "kw"}, {"enum class ", "kw"},
    {"public:", "kw"}, {"private:", "kw"}, {"protected:", "kw"},
    {"template <typename T>", "snip"}, {"template ", "kw"}, {"typename ", "kw"},
    {"virtual ", "kw"}, {"override", "kw"}, {"final", "kw"},
    {"explicit ", "kw"}, {"friend ", "kw"}, {"operator", "kw"},
    {"inline ", "kw"}, {"static ", "kw"}, {"extern ", "kw"}, {"mutable ", "kw"},
    {"const ", "kw"}, {"constexpr ", "kw"}, {"noexcept", "kw"}, {"volatile ", "kw"},
    {"auto ", "kw"}, {"decltype()", "kw"}, {"typedef ", "kw"},
    {"new ", "kw"}, {"delete ", "kw"}, {"delete[] ", "kw"},
    {"this->", "kw"}, {"nullptr", "const"}, {"true", "const"}, {"false", "const"},
    {"if () {", "snip"}, {"else if () {", "snip"}, {"else {", "snip"},
    {"switch () {", "snip"}, {"case ", "kw"}, {"default:", "kw"},
    {"while () {", "snip"}, {"do {", "snip"},
    {"for (int i = 0; i < n; i++) {", "snip"}, {"for (auto &x : ) {", "snip"},
    {"break;", "kw"}, {"continue;", "kw"}, {"return ", "kw"}, {"return 0;", "snip"},
    {"try {", "snip"}, {"catch (const std::exception &e) {", "snip"}, {"throw ", "kw"},
    {"static_cast<>()", "kw"}, {"dynamic_cast<>()", "kw"},
    {"reinterpret_cast<>()", "kw"}, {"const_cast<>()", "kw"},
    {"sizeof()", "kw"},
    /* C++ types */
    {"int ", "type"}, {"long long ", "type"}, {"double ", "type"}, {"float ", "type"},
    {"bool ", "type"}, {"char ", "type"}, {"void ", "type"}, {"unsigned ", "type"},
    {"short ", "type"}, {"size_t", "type"}, {"ssize_t", "type"},
    {"uint8_t", "type"}, {"uint16_t", "type"}, {"uint32_t", "type"}, {"uint64_t", "type"},
    {"int8_t", "type"}, {"int16_t", "type"}, {"int32_t", "type"}, {"int64_t", "type"},
    /* C++ std:: and unqualified STL */
    {"std::cout << ", "std"}, {"std::cout << \"\" << \"\\n\";", "snip"}, {"std::cout << \"\" << std::endl;", "snip"},
    {"std::cin >> ", "std"}, {"std::cerr << ", "std"},
    {"std::endl", "std"}, {"std::string", "std"}, {"std::vector<>", "std"},
    {"std::map<>", "std"}, {"std::unordered_map<>", "std"}, {"std::set<>", "std"},
    {"std::pair<>", "std"}, {"std::array<>", "std"}, {"std::queue<>", "std"},
    {"std::stack<>", "std"}, {"std::unique_ptr<>", "std"}, {"std::shared_ptr<>", "std"},
    {"std::make_unique<>()", "std"}, {"std::make_shared<>()", "std"},
    {"std::ifstream", "std"}, {"std::ofstream", "std"}, {"std::stringstream", "std"},
    {"std::getline()", "std"}, {"std::to_string()", "std"}, {"std::stoi()", "std"},
    {"std::stod()", "std"}, {"std::min()", "std"}, {"std::max()", "std"},
    {"std::sort()", "std"}, {"std::find()", "std"}, {"std::reverse()", "std"},
    {"std::swap()", "std"}, {"std::move()", "std"}, {"std::abs()", "std"},
    {"std::pow()", "std"}, {"std::sqrt()", "std"},
    {"std::rand()", "std"}, {"std::srand()", "std"}, {"std::time()", "std"},
    {"cout << ", "std"}, {"cout << \"\" << \"\\n\";", "snip"}, {"cout << \"\" << endl;", "snip"},
    {"cin >> ", "std"}, {"cerr << ", "std"}, {"endl", "std"},
    {"string ", "type"}, {"vector<>", "type"}, {"map<>", "type"}, {"set<>", "type"},
    {"pair<>", "type"}, {"getline()", "fn"}, {"push_back()", "fn"}, {"emplace_back()", "fn"},
    {"size()", "fn"}, {"empty()", "fn"}, {"clear()", "fn"}, {"begin()", "fn"}, {"end()", "fn"},
    {"int main()", "snip"}, {"int main(int argc, char **argv)", "snip"},
    /* C stdlib */
    {"printf()", "fn"}, {"fprintf()", "fn"}, {"sprintf()", "fn"},
    {"snprintf()", "fn"}, {"scanf()", "fn"}, {"malloc()", "fn"},
    {"calloc()", "fn"}, {"realloc()", "fn"}, {"free()", "fn"},
    {"memcpy()", "fn"}, {"memmove()", "fn"}, {"memset()", "fn"},
    {"strlen()", "fn"}, {"strcmp()", "fn"}, {"strncmp()", "fn"},
    {"strchr()", "fn"}, {"strstr()", "fn"}, {"FILE", "type"}, {"NULL", "const"},
    {NULL, NULL}
};

static const AcEntry JAVA_ENTRIES[] = {
    {"System.out.println()", "fn"}, {"System.out.print()", "fn"},
    {"public static void main(String[] args)", "snip"},
    {"public class ", "kw"}, {"public ", "kw"}, {"private ", "kw"},
    {"protected ", "kw"}, {"class ", "kw"}, {"interface ", "kw"},
    {"extends ", "kw"}, {"implements ", "kw"}, {"return ", "kw"},
    {"@Override", "ann"}, {"ArrayList<>", "type"}, {"HashMap<>", "type"},
    {"HashSet<>", "type"}, {"String", "type"}, {"Integer", "type"},
    {"Boolean", "type"}, {"Double", "type"}, {"Optional", "type"},
    {"Scanner", "type"}, {"List", "type"}, {"Map", "type"}, {"Set", "type"},
    {"Object", "type"}, {"true", "const"}, {"false", "const"}, {"null", "const"},
    {NULL, NULL}
};

static const AcEntry LUA_ENTRIES[] = {
    {"local ", "kw"}, {"local function ", "kw"}, {"function ", "kw"},
    {"elseif ", "kw"}, {"return ", "kw"}, {"repeat", "kw"}, {"until ", "kw"},
    {"for k, v in pairs() do", "snip"}, {"for i, v in ipairs() do", "snip"},
    {"for i = 1, n do", "snip"},
    {"print()", "fn"}, {"require()", "fn"}, {"pairs()", "fn"},
    {"ipairs()", "fn"}, {"next()", "fn"}, {"type()", "fn"},
    {"tonumber()", "fn"}, {"tostring()", "fn"}, {"select()", "fn"},
    {"unpack()", "fn"}, {"pcall()", "fn"}, {"xpcall()", "fn"},
    {"error()", "fn"}, {"assert()", "fn"}, {"setmetatable()", "fn"},
    {"getmetatable()", "fn"}, {"rawget()", "fn"}, {"rawset()", "fn"},
    {"rawequal()", "fn"}, {"rawlen()", "fn"}, {"collectgarbage()", "fn"},
    {"load()", "fn"}, {"dofile()", "fn"}, {"loadfile()", "fn"},
    {"table.insert()", "fn"}, {"table.remove()", "fn"},
    {"table.concat()", "fn"}, {"table.sort()", "fn"},
    {"table.unpack()", "fn"}, {"table.pack()", "fn"},
    {"string.format()", "fn"}, {"string.sub()", "fn"},
    {"string.find()", "fn"}, {"string.match()", "fn"},
    {"string.gmatch()", "fn"}, {"string.gsub()", "fn"},
    {"string.len()", "fn"}, {"string.lower()", "fn"},
    {"string.upper()", "fn"}, {"string.rep()", "fn"},
    {"string.byte()", "fn"}, {"string.char()", "fn"},
    {"math.floor()", "fn"}, {"math.ceil()", "fn"}, {"math.abs()", "fn"},
    {"math.min()", "fn"}, {"math.max()", "fn"}, {"math.sqrt()", "fn"},
    {"math.random()", "fn"}, {"math.randomseed()", "fn"},
    {"math.huge", "const"}, {"math.pi", "const"},
    {"io.open()", "fn"}, {"io.read()", "fn"}, {"io.write()", "fn"},
    {"io.popen()", "fn"}, {"io.lines()", "fn"}, {"io.close()", "fn"},
    {"os.getenv()", "fn"}, {"os.execute()", "fn"}, {"os.time()", "fn"},
    {"os.date()", "fn"}, {"os.clock()", "fn"}, {"os.exit()", "fn"},
    {"coroutine.create()", "fn"}, {"coroutine.resume()", "fn"},
    {"coroutine.yield()", "fn"}, {"coroutine.status()", "fn"},
    {"coroutine.wrap()", "fn"}, {"debug.traceback()", "fn"},
    {"package.path", "var"}, {"package.cpath", "var"},
    {"true", "const"}, {"false", "const"}, {"nil", "const"},
    {"self", "var"}, {"_G", "var"}, {"_VERSION", "const"},
    {NULL, NULL}
};

static int is_ident(unsigned char c) {
    return isalnum(c) || c == '_' || c == '#' || c == '@';
}

static int ci_starts_with(const char *word, const char *prefix, int plen) {
    for (int i = 0; i < plen; i++) {
        if (!word[i]) return 0;
        if (tolower((unsigned char)word[i]) != tolower((unsigned char)prefix[i])) return 0;
    }
    return 1;
}

static void ac_add_item(const char *word, const char *kind, const char *prefix, int plen) {
    if (E.ac_count >= MAX_AC_ITEMS) return;
    if (!ci_starts_with(word, prefix, plen)) return;
    /* Skip exact identical single-word match without extra parens */
    if ((int)strlen(word) == plen && strncmp(word, prefix, (size_t)plen) == 0) return;

    for (int i = 0; i < E.ac_count; i++) {
        if (strcmp(E.ac_items[i], word) == 0) return;
    }
    snprintf(E.ac_items[E.ac_count], sizeof(E.ac_items[0]), "%s", word);
    snprintf(E.ac_kinds[E.ac_count], sizeof(E.ac_kinds[0]), "%s", kind);
    E.ac_count++;
}

static void ac_match_entry(const char *word, const char *kind,
                               const char *prefix, int plen,
                               const char *dprefix, int dplen, int dot_off) {
    if (dplen > 0 && ci_starts_with(word, dprefix, dplen)) {
        if ((int)strlen(word) > dot_off) {
            ac_add_item(word + dot_off, kind, prefix, plen);
            return;
        }
    }
    if (plen > 0) {
        ac_add_item(word, kind, prefix, plen);
    }
}

static const ConfOptDoc *conf_find_opt(const char *key) {
    if (!key || !key[0]) return NULL;
    for (int i = 0; CONF_OPTS[i].key; i++) {
        if (strcmp(CONF_OPTS[i].key, key) == 0) return &CONF_OPTS[i];
    }
    return NULL;
}

/* Extract the config key on a line (before '=' or first identifier on line).
 * Sets *eq_pos_out to index of '=' if present, else -1. Returns 1 if key found. */
static int conf_parse_line_key(const Line *ln, char *key_out, size_t key_sz, int *eq_pos_out) {
    if (eq_pos_out) *eq_pos_out = -1;
    if (key_out && key_sz > 0) key_out[0] = '\0';
    if (!ln || ln->size <= 0) return 0;

    int i = 0;
    while (i < ln->size && isspace((unsigned char)ln->chars[i])) i++;
    if (i >= ln->size || ln->chars[i] == '#' || ln->chars[i] == ';' || ln->chars[i] == '[') {
        return 0;
    }

    int kstart = i;
    while (i < ln->size && (isalnum((unsigned char)ln->chars[i]) ||
                            ln->chars[i] == '_' || ln->chars[i] == '-' || ln->chars[i] == '.')) {
        i++;
    }
    int klen = i - kstart;
    if (klen <= 0) return 0;

    int j = i;
    while (j < ln->size && (ln->chars[j] == ' ' || ln->chars[j] == '\t')) j++;
    if (j < ln->size && ln->chars[j] == '=') {
        if (eq_pos_out) *eq_pos_out = j;
    }

    if (key_out && key_sz > 0) {
        size_t copy = (size_t)klen < key_sz - 1 ? (size_t)klen : key_sz - 1;
        memcpy(key_out, ln->chars + kstart, copy);
        key_out[copy] = '\0';
    }
    return 1;
}

static void ac_refresh_conf(Buffer *b, const Line *ln, int end,
                            const char *prefix, int plen, int force) {
    /* Ignore comment lines */
    int first = 0;
    while (first < ln->size && isspace((unsigned char)ln->chars[first])) first++;
    if (first < ln->size && (ln->chars[first] == '#' || ln->chars[first] == ';')) {
        ac_dismiss();
        return;
    }

    char line_key[64];
    int eq_pos = -1;
    conf_parse_line_key(ln, line_key, sizeof(line_key), &eq_pos);

    int after_eq = (eq_pos >= 0 && end > eq_pos);
    const ConfOptDoc *doc = after_eq ? conf_find_opt(line_key) : NULL;

    int min_ch = E.cfg.autocomplete_min_chars > 0 ? E.cfg.autocomplete_min_chars : 2;
    if (!force) {
        if (after_eq && doc) {
            /* Open value completions right after '= ' or as soon as 1 char is typed */
            int after_eq_ws = (plen == 0 && end == eq_pos + 2 && ln->chars[eq_pos + 1] == ' ');
            if (plen < 1 && !after_eq_ws) {
                ac_dismiss();
                return;
            }
        } else if (plen < min_ch) {
            ac_dismiss();
            return;
        }
    }

    E.ac_count = 0;
    E.ac_sel = 0;
    E.ac_prefix_len = plen;

    if (after_eq) {
        if (doc) {
            if (strcmp(doc->key, "theme") == 0) {
                for (int i = 0; CONF_THEMES[i]; i++)
                    ac_add_item(CONF_THEMES[i], "theme", prefix, plen);
            } else if (strcmp(doc->key, "sidebar_side") == 0) {
                ac_add_item("left", "val", prefix, plen);
                ac_add_item("right", "val", prefix, plen);
            } else if (strcmp(doc->key, "plugin") == 0) {
                for (int i = 0; CONF_PLUGINS[i]; i++)
                    ac_add_item(CONF_PLUGINS[i], "plug", prefix, plen);
            } else if (strcmp(doc->key, "cursorline") == 0) {
                for (int i = 0; CONF_CURSORLINE_VALS[i]; i++)
                    ac_add_item(CONF_CURSORLINE_VALS[i], "clr", prefix, plen);
            } else if (strcmp(doc->type, "bool") == 0) {
                ac_add_item("true", "bool", prefix, plen);
                ac_add_item("false", "bool", prefix, plen);
            } else if (strcmp(doc->key, "tab_size") == 0) {
                ac_add_item("2", "num", prefix, plen);
                ac_add_item("4", "num", prefix, plen);
                ac_add_item("8", "num", prefix, plen);
            } else if (strcmp(doc->key, "colorcolumn") == 0) {
                ac_add_item("0", "num", prefix, plen);
                ac_add_item("80", "num", prefix, plen);
                ac_add_item("100", "num", prefix, plen);
                ac_add_item("120", "num", prefix, plen);
            } else if (strcmp(doc->key, "scrolloff") == 0) {
                ac_add_item("0", "num", prefix, plen);
                ac_add_item("4", "num", prefix, plen);
                ac_add_item("8", "num", prefix, plen);
            } else if (strcmp(doc->key, "sidebar_width") == 0) {
                ac_add_item("24", "num", prefix, plen);
                ac_add_item("28", "num", prefix, plen);
                ac_add_item("32", "num", prefix, plen);
            } else if (strcmp(doc->key, "output_height") == 0) {
                ac_add_item("8", "num", prefix, plen);
                ac_add_item("12", "num", prefix, plen);
                ac_add_item("16", "num", prefix, plen);
            } else if (strcmp(doc->key, "undo_levels") == 0) {
                ac_add_item("500", "num", prefix, plen);
                ac_add_item("1000", "num", prefix, plen);
            } else if (strcmp(doc->key, "autocomplete_min_chars") == 0) {
                ac_add_item("1", "num", prefix, plen);
                ac_add_item("2", "num", prefix, plen);
                ac_add_item("3", "num", prefix, plen);
            }
        } else {
            for (int i = 0; CONF_GENERIC_VALS[i]; i++)
                ac_add_item(CONF_GENERIC_VALS[i], "val", prefix, plen);
        }
    } else {
        /* Key position: suggest cti.conf options */
        int has_eq_ahead = (eq_pos >= 0);
        for (int i = 0; CONF_OPTS[i].key; i++) {
            char item[64];
            if (has_eq_ahead) {
                snprintf(item, sizeof(item), "%s", CONF_OPTS[i].key);
            } else {
                snprintf(item, sizeof(item), "%s = ", CONF_OPTS[i].key);
            }
            ac_add_item(item, CONF_OPTS[i].type, prefix, plen);
        }
    }

    /* Also collect identifiers from current buffer for generic .conf files */
    int max_scan = b->num_lines < 400 ? b->num_lines : 400;
    for (int r = 0; r < max_scan && E.ac_count < MAX_AC_ITEMS && plen > 0; r++) {
        Line *sl = &b->lines[r];
        int i = 0;
        while (i < sl->size && E.ac_count < MAX_AC_ITEMS) {
            if (isalpha((unsigned char)sl->chars[i]) || sl->chars[i] == '_') {
                int j = i;
                while (j < sl->size && (isalnum((unsigned char)sl->chars[j]) || sl->chars[j] == '_')) {
                    j++;
                }
                int wl = j - i;
                if (wl > plen && wl < 60) {
                    char wbuf[64];
                    memcpy(wbuf, sl->chars + i, (size_t)wl);
                    wbuf[wl] = '\0';
                    ac_add_item(wbuf, "var", prefix, plen);
                }
                i = j;
            } else {
                i++;
            }
        }
    }

    E.ac_visible = (E.ac_count > 0);
}

void ac_dismiss(void) {
    E.ac_visible = 0;
    E.ac_count = 0;
    E.ac_sel = 0;
    E.ac_prefix_len = 0;
}

void ac_refresh(Buffer *b, int force) {
    if (!b || b->cy < 0 || b->cy >= b->num_lines) {
        ac_dismiss();
        return;
    }
    if (!force && !E.cfg.auto_complete) {
        ac_dismiss();
        return;
    }

    Line *ln = &b->lines[b->cy];
    int end = b->cx;
    if (end > ln->size) end = ln->size;
    int start = end;
    while (start > 0 && (is_ident((unsigned char)ln->chars[start - 1]) ||
                         (b->syntax_id == SYN_CONF && ln->chars[start - 1] == '-'))) {
        start--;
    }

    int plen = end - start;
    if (plen > 48) {
        ac_dismiss();
        return;
    }

    char prefix[64];
    if (plen > 0) memcpy(prefix, ln->chars + start, (size_t)plen);
    prefix[plen] = '\0';

    if (b->syntax_id == SYN_CONF) {
        ac_refresh_conf(b, ln, end, prefix, plen, force);
        return;
    }

    int has_dot_ctx = (start >= 2 &&
                       (ln->chars[start - 1] == '.' || ln->chars[start - 1] == ':') &&
                       is_ident((unsigned char)ln->chars[start - 2]));

    int min_ch = E.cfg.autocomplete_min_chars > 0 ? E.cfg.autocomplete_min_chars : 2;
    if (!force && plen < min_ch) {
        ac_dismiss();
        return;
    }
    if (force && plen == 0 && !has_dot_ctx && E.lsp_ac_count == 0) {
        ac_dismiss();
        return;
    }

    char dprefix[96];
    int dplen = 0;
    int dot_off = 0;
    dprefix[0] = '\0';
    if (has_dot_ctx) {
        int dstart = start - 1;
        while (dstart > 0 && (is_ident((unsigned char)ln->chars[dstart - 1]) ||
                              ln->chars[dstart - 1] == '.' || ln->chars[dstart - 1] == ':')) {
            dstart--;
        }
        int cand_len = end - dstart;
        if (cand_len > 0 && cand_len < (int)sizeof(dprefix)) {
            memcpy(dprefix, ln->chars + dstart, (size_t)cand_len);
            dprefix[cand_len] = '\0';
            dplen = cand_len;
            dot_off = start - dstart;
        }
    }

    E.ac_count = 0;
    E.ac_sel = 0;
    E.ac_prefix_len = plen;

    /* Live LSP completion items take priority */
    for (int i = 0; i < E.lsp_ac_count && E.ac_count < MAX_AC_ITEMS; i++) {
        ac_add_item(E.lsp_ac_items[i],
                    E.lsp_ac_kinds[i][0] ? E.lsp_ac_kinds[i] : "lsp",
                    prefix, plen);
    }

    int syn = b->syntax_id;
    if (syn == SYN_PYTHON) {
        for (int i = 0; PY_ENTRIES[i].word; i++)
            ac_match_entry(PY_ENTRIES[i].word, PY_ENTRIES[i].kind, prefix, plen, dprefix, dplen, dot_off);
    } else if (syn == SYN_C) {
        for (int i = 0; C_ENTRIES[i].word; i++)
            ac_match_entry(C_ENTRIES[i].word, C_ENTRIES[i].kind, prefix, plen, dprefix, dplen, dot_off);
    } else if (syn == SYN_JAVA) {
        for (int i = 0; JAVA_ENTRIES[i].word; i++)
            ac_match_entry(JAVA_ENTRIES[i].word, JAVA_ENTRIES[i].kind, prefix, plen, dprefix, dplen, dot_off);
    } else if (syn == SYN_LUA) {
        for (int i = 0; LUA_ENTRIES[i].word; i++)
            ac_match_entry(LUA_ENTRIES[i].word, LUA_ENTRIES[i].kind, prefix, plen, dprefix, dplen, dot_off);
    } else if (syn == SYN_NONE) {
        /* Helpful defaults even before filetype is detected */
        for (int i = 0; PY_ENTRIES[i].word; i++)
            ac_match_entry(PY_ENTRIES[i].word, PY_ENTRIES[i].kind, prefix, plen, dprefix, dplen, dot_off);
        for (int i = 0; C_ENTRIES[i].word; i++)
            ac_match_entry(C_ENTRIES[i].word, C_ENTRIES[i].kind, prefix, plen, dprefix, dplen, dot_off);
    }

    /* Words loaded from installed plugins */
    for (int i = 0; i < E.num_plugin_words; i++) {
        if (E.plugin_words[i].lang_id == 0 || E.plugin_words[i].lang_id == syn) {
            ac_match_entry(E.plugin_words[i].word, E.plugin_words[i].kind, prefix, plen, dprefix, dplen, dot_off);
        }
    }

    /* Identifiers from current buffer */
    int max_scan = b->num_lines < 400 ? b->num_lines : 400;
    for (int r = 0; r < max_scan && E.ac_count < MAX_AC_ITEMS && plen > 0; r++) {
        Line *sl = &b->lines[r];
        int i = 0;
        while (i < sl->size && E.ac_count < MAX_AC_ITEMS) {
            if (isalpha((unsigned char)sl->chars[i]) || sl->chars[i] == '_') {
                int j = i;
                while (j < sl->size && (isalnum((unsigned char)sl->chars[j]) || sl->chars[j] == '_')) {
                    j++;
                }
                int wl = j - i;
                if (wl > plen && wl < 60) {
                    char wbuf[64];
                    memcpy(wbuf, sl->chars + i, (size_t)wl);
                    wbuf[wl] = '\0';
                    ac_add_item(wbuf, "var", prefix, plen);
                }
                i = j;
            } else {
                i++;
            }
        }
    }

    E.ac_visible = (E.ac_count > 0);
}

void ac_move(int delta) {
    if (!E.ac_visible || E.ac_count == 0) return;
    E.ac_sel = (E.ac_sel + delta + E.ac_count * 4) % E.ac_count;
}

void ac_accept(Buffer *b) {
    if (!E.ac_visible || E.ac_sel < 0 || E.ac_sel >= E.ac_count) return;
    char word[64];
    snprintf(word, sizeof(word), "%s", E.ac_items[E.ac_sel]);
    int wlen = (int)strlen(word);

    for (int i = 0; i < E.ac_prefix_len; i++) {
        buf_backspace(b);
    }
    buf_insert_bytes(b, word, wlen);

    /* Place cursor inside () if completion ends with () */
    if (wlen >= 2 && word[wlen - 2] == '(' && word[wlen - 1] == ')') {
        b->cx--;
    }

    ac_dismiss();

    /* In .conf files, accepting "key = " immediately opens value suggestions */
    if (b->syntax_id == SYN_CONF && wlen >= 3 &&
        strcmp(word + wlen - 3, " = ") == 0) {
        ac_refresh(b, 1);
    }
}

int ac_conf_hint_for_item(const char *item, char *out, size_t out_sz) {
    if (!item || !item[0] || !out || out_sz == 0) return 0;
    char key[64];
    int i = 0;
    while (item[i] && item[i] != ' ' && item[i] != '=' && i < (int)sizeof(key) - 1) {
        key[i] = item[i];
        i++;
    }
    key[i] = '\0';
    const ConfOptDoc *doc = conf_find_opt(key);
    if (!doc) return 0;
    snprintf(out, out_sz, "[conf] %s (%s, default: %s) — %s",
             doc->key, doc->type, doc->def, doc->desc);
    return 1;
}

int ac_conf_hint_for_line(Buffer *b, char *out, size_t out_sz) {
    if (!b || b->syntax_id != SYN_CONF || b->cy < 0 || b->cy >= b->num_lines || !out || out_sz == 0) {
        return 0;
    }
    char key[64];
    if (!conf_parse_line_key(&b->lines[b->cy], key, sizeof(key), NULL)) return 0;
    const ConfOptDoc *doc = conf_find_opt(key);
    if (!doc) return 0;
    snprintf(out, out_sz, "[conf] %s (%s, default: %s) — %s  [K: details]",
             doc->key, doc->type, doc->def, doc->desc);
    return 1;
}

int ac_conf_show_hover(Buffer *b) {
    if (!b || b->syntax_id != SYN_CONF || b->cy < 0 || b->cy >= b->num_lines) return 0;
    char key[64];
    if (!conf_parse_line_key(&b->lines[b->cy], key, sizeof(key), NULL)) return 0;
    const ConfOptDoc *doc = conf_find_opt(key);
    if (!doc) return 0;

    E.hover_count = 0;
    snprintf(E.hover_lines[E.hover_count++], sizeof(E.hover_lines[0]),
             "%s  [%s]", doc->key, doc->type);
    snprintf(E.hover_lines[E.hover_count++], sizeof(E.hover_lines[0]),
             "Default: %s", doc->def);
    snprintf(E.hover_lines[E.hover_count++], sizeof(E.hover_lines[0]),
             "Values:  %s", doc->values);
    snprintf(E.hover_lines[E.hover_count++], sizeof(E.hover_lines[0]),
             "%s", doc->desc);
    snprintf(E.hover_lines[E.hover_count++], sizeof(E.hover_lines[0]),
             "Tip: save (:w) and run :reload to apply live");
    E.hover_visible = 1;
    return 1;
}
