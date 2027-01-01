#pragma once
#include <cstring>
#include <string_view>

namespace file_types {
inline bool cpp(const char *path) {
    const char *dot = path ? std::strrchr(path, '.') : nullptr;
    if (!dot) return false;
    std::string_view ext(dot);
    return ext == ".cpp" || ext == ".cc" || ext == ".cxx" || ext == ".C" ||
           ext == ".hpp" || ext == ".hh" || ext == ".hxx" || ext == ".ipp" ||
           ext == ".tpp" || ext == ".cppm" || ext == ".ixx" || ext == ".c++" || ext == ".h++";
}

// One Nerd Font cell and a separating space. Match special names before suffixes.
inline const char *icon(const char *base) {
    if (!base || !*base) return "";
    struct Entry { std::string_view key; const char *glyph; };
    static constexpr Entry names[] = {
        {"Makefile"," "}, {"makefile"," "}, {"GNUmakefile"," "},
        {"CMakeLists.txt"," "}, {"Dockerfile"," "}, {"Containerfile"," "},
        {"README"," "}, {"README.md"," "}, {"LICENSE"," "}, {"LICENSE.md"," "},
        {"Cargo.toml"," "}, {"go.mod"," "}, {"package.json"," "},
        {".bashrc"," "}, {".zshrc"," "}, {".profile"," "}, {".env"," "},
        {".gitignore"," "}, {".gitattributes"," "}, {".gitmodules"," "}
    };
    static constexpr Entry suffixes[] = {
        {".c"," "}, {".h"," "}, {".ino"," "}, {".asm"," "}, {".s"," "}, {".S"," "},
        {".py"," "}, {".pyw"," "}, {".java"," "}, {".js"," "}, {".mjs"," "},
        {".cjs"," "}, {".ts"," "}, {".mts"," "}, {".jsx"," "}, {".tsx"," "},
        {".lua"," "}, {".rockspec"," "}, {".go"," "}, {".rs"," "}, {".rb"," "},
        {".pl"," "}, {".pm"," "}, {".php"," "}, {".cs"," "}, {".zig"," "},
        {".kt"," "}, {".kts"," "}, {".swift"," "}, {".dart"," "},
        {".sh"," "}, {".bash"," "}, {".mksh"," "}, {".zsh"," "}, {".fish"," "},
        {".awk"," "}, {".mk"," "}, {".cmake"," "}, {".diff"," "}, {".patch"," "},
        {".html"," "}, {".htm"," "}, {".css"," "}, {".scss"," "}, {".sass"," "},
        {".vue"," "}, {".xml"," "}, {".json"," "}, {".jsonc"," "}, {".sql"," "},
        {".db"," "}, {".sqlite"," "}, {".yaml"," "}, {".yml"," "}, {".toml"," "},
        {".conf"," "}, {".ini"," "}, {".cfg"," "}, {".yuck"," "}, {".rasi"," "},
        {".md"," "}, {".markdown"," "}, {".txt"," "}, {".log"," "}, {".pdf"," "},
        {".csv"," "}, {".png"," "}, {".jpg"," "}, {".jpeg"," "}, {".gif"," "},
        {".webp"," "}, {".svg"," "}, {".ico"," "}, {".mp3"," "}, {".wav"," "},
        {".flac"," "}, {".ogg"," "}, {".mp4"," "}, {".mkv"," "}, {".webm"," "},
        {".zip"," "}, {".tar"," "}, {".gz"," "}, {".xz"," "}, {".txz"," "},
        {".zst"," "}, {".7z"," "}, {".rar"," "}, {".o"," "}, {".so"," "},
        {".a"," "}, {".bin"," "}, {".lock"," "}, {".ttf"," "}, {".otf"," "}
    };
    if (cpp(base)) return " ";
    std::string_view name(base);
    for (const auto& entry : names)
        if (entry.key == name) return entry.glyph;
    const char *dot = std::strrchr(base, '.');
    if (dot) {
        std::string_view ext(dot);
        for (const auto& entry : suffixes)
            if (entry.key == ext) return entry.glyph;
    }
    return " ";
}
} // namespace file_types
