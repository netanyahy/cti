#!/usr/bin/awk -f
# cti_nm_report.awk — Analyzes `nm -S --size-sort cti` output:
# summarizes C++ vs x86_64 ASM symbol counts, sizes, and top-15 largest symbols.

BEGIN {
    total_syms = 0
    total_bytes = 0
    asm_syms = 0
    asm_bytes = 0
    cpp_syms = 0
    cpp_bytes = 0
}

NF >= 4 && ($3 == "T" || $3 == "t") {
    size = strtonum("0x" $2)
    name = $4
    total_syms++
    total_bytes += size

    if (name ~ /^cti_asm_/ || name ~ /^utf8_/) {
        asm_syms++
        asm_bytes += size
        tag = "ASM"
    } else {
        cpp_syms++
        cpp_bytes += size
        tag = "C++"
    }

    idx = total_syms
    sym_name[idx] = name
    sym_size[idx] = size
    sym_tag[idx]  = tag
}

END {
    printf "\033[1;35m==> cti ELF Symbol Size Report (AWK)\033[0m\n"
    printf "  Total text symbols : %d (%d bytes / %.2f KiB)\n", total_syms, total_bytes, total_bytes / 1024.0
    printf "  C++ functions      : %d (%d bytes)\n", cpp_syms, cpp_bytes
    printf "  x86_64 ASM funcs   : %d (%d bytes)\n", asm_syms, asm_bytes
    printf "\n  Top 15 largest functions in binary:\n"
    printf "  %-6s %8s  %s\n", "Kind", "Bytes", "Symbol"
    printf "  ------------------------------------------------\n"

    start = total_syms - 14
    if (start < 1) start = 1
    for (i = total_syms; i >= start; i--) {
        printf "  %-6s %8d  %s\n", sym_tag[i], sym_size[i], sym_name[i]
    }
}
