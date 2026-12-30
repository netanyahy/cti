/*
 * Pure x86_64 Assembly (System V AMD64 ABI) syntax-highlighting hot path for cti.
 * Replaces repeated isspace/strchr/strlen/strncmp calls with O(1) lookup tables
 * and register-only loops.
 */

.section .rodata
.align 64
/* 256-byte lookup table for cti_asm_is_sep(c):
 * 1 for '\0', whitespace (9..13, 32), and separator punctuation
 */
.Lsep_table:
    /* 0x00..0x0F: NUL(0), TAB(9), LF(10), VT(11), FF(12), CR(13) */
    .byte 1,0,0,0,0,0,0,0, 0,1,1,1,1,1,0,0
    /* 0x10..0x1F */
    .byte 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
    /* 0x20..0x2F: ' '(32), '!'(33), '%'(37), '&'(38), '('(40), ')'(41), '*'(42), '+'(43), ','(44), '-'(45), '.'(46), '/'(47) */
    .byte 1,1,0,0,0,1,1,0, 1,1,1,1,1,1,1,1
    /* 0x30..0x3F: ':'(58), ';'(59), '<'(60), '='(61), '>'(62) */
    .byte 0,0,0,0,0,0,0,0, 0,0,1,1,1,1,1,0
    /* 0x40..0x4F: '@'(64) */
    .byte 1,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
    /* 0x50..0x5F: '['(91), ']'(93), '^'(94) */
    .byte 0,0,0,0,0,0,0,0, 0,0,0,1,0,1,1,0
    /* 0x60..0x6F */
    .byte 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
    /* 0x70..0x7F: '{'(123), '|'(124), '}'(125), '~'(126) */
    .byte 0,0,0,0,0,0,0,0, 0,0,0,1,1,1,1,0
    /* 0x80..0xFF: non-ASCII */
    .fill 128, 1, 0

.text

/* int cti_asm_is_sep(int c)
 * %edi = c -> %eax = 0 or 1
 */
.globl cti_asm_is_sep
.type cti_asm_is_sep, @function
cti_asm_is_sep:
    movzbl  %dil, %ecx
    lea     .Lsep_table(%rip), %rax
    movzbl  (%rax, %rcx), %eax
    ret
.size cti_asm_is_sep, .-cti_asm_is_sep

/* int cti_asm_is_ident_start(unsigned char c)
 * A..Z, a..z, '_'
 */
.globl cti_asm_is_ident_start
.type cti_asm_is_ident_start, @function
cti_asm_is_ident_start:
    movzbl  %dil, %ecx
    cmp     $'_' , %ecx
    je      .Lid_yes
    or      $0x20, %ecx             /* fold uppercase -> lowercase */
    sub     $'a', %ecx
    cmp     $26, %ecx
    jb      .Lid_yes
    xor     %eax, %eax
    ret
.Lid_yes:
    mov     $1, %eax
    ret
.size cti_asm_is_ident_start, .-cti_asm_is_ident_start

/* int cti_asm_is_ident_char(unsigned char c)
 * A..Z, a..z, 0..9, '_'
 */
.globl cti_asm_is_ident_char
.type cti_asm_is_ident_char, @function
cti_asm_is_ident_char:
    movzbl  %dil, %ecx
    cmp     $'_' , %ecx
    je      .Lic_yes
    lea     -'0'(%rcx), %eax
    cmp     $10, %eax
    jb      .Lic_yes
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jb      .Lic_yes
    xor     %eax, %eax
    ret
.Lic_yes:
    mov     $1, %eax
    ret
.size cti_asm_is_ident_char, .-cti_asm_is_ident_char

/* int cti_asm_is_conf_key_char(unsigned char c)
 * A..Z, a..z, 0..9, '_', '-', '.'
 */
.globl cti_asm_is_conf_key_char
.type cti_asm_is_conf_key_char, @function
cti_asm_is_conf_key_char:
    movzbl  %dil, %ecx
    cmp     $'_' , %ecx
    je      .Lck_yes
    cmp     $'-', %ecx
    je      .Lck_yes
    cmp     $'.', %ecx
    je      .Lck_yes
    lea     -'0'(%rcx), %eax
    cmp     $10, %eax
    jb      .Lck_yes
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jb      .Lck_yes
    xor     %eax, %eax
    ret
.Lck_yes:
    mov     $1, %eax
    ret
.size cti_asm_is_conf_key_char, .-cti_asm_is_conf_key_char

/* int cti_asm_match_kw(const char *s, int rem, const char **kws)
 * %rdi = s, %esi = rem, %rdx = kws -> %eax = matched keyword length or 0
 */
.globl cti_asm_match_kw
.type cti_asm_match_kw, @function
cti_asm_match_kw:
    test    %rdx, %rdx
    jz      .Lkw_none
    lea     .Lsep_table(%rip), %r10
.Lkw_next:
    mov     (%rdx), %r8             /* kw = *kws */
    test    %r8, %r8
    jz      .Lkw_none
    xor     %ecx, %ecx              /* k = 0 */
.Lkw_cmp:
    movzbl  (%r8, %rcx), %r9d       /* kw[k] */
    test    %r9d, %r9d
    jz      .Lkw_end_of_kw
    cmp     %esi, %ecx              /* k >= rem ? */
    jge     .Lkw_mismatch
    movzbl  (%rdi, %rcx), %eax      /* s[k] */
    cmp     %r9d, %eax
    jne     .Lkw_mismatch
    inc     %rcx
    jmp     .Lkw_cmp
.Lkw_end_of_kw:
    /* All bytes of kw matched and k <= rem; check is_sep(s[k]) */
    movzbl  (%rdi, %rcx), %eax
    movzbl  (%r10, %rax), %r9d
    test    %r9d, %r9d
    jz      .Lkw_mismatch
    mov     %ecx, %eax
    ret
.Lkw_mismatch:
    add     $8, %rdx
    jmp     .Lkw_next
.Lkw_none:
    xor     %eax, %eax
    ret
.size cti_asm_match_kw, .-cti_asm_match_kw

/* int cti_asm_match_lua_open_bracket(const char *s, int rem, int *eq_out)
 * %rdi = s, %esi = rem, %rdx = eq_out -> %eax = 2 + eq or 0
 */
.globl cti_asm_match_lua_open_bracket
.type cti_asm_match_lua_open_bracket, @function
cti_asm_match_lua_open_bracket:
    cmp     $2, %esi
    jl      .Llo_fail
    cmpb    $'[', (%rdi)
    jne     .Llo_fail
    xor     %ecx, %ecx              /* eq = 0 */
.Llo_loop:
    lea     1(%rcx), %eax           /* 1 + eq */
    cmp     %esi, %eax
    jge     .Llo_fail
    cmp     $9, %ecx
    jge     .Llo_check
    cmpb    $'=', (%rdi, %rax)
    jne     .Llo_check
    inc     %ecx
    jmp     .Llo_loop
.Llo_check:
    lea     1(%rcx), %eax
    cmp     %esi, %eax
    jge     .Llo_fail
    cmpb    $'[', (%rdi, %rax)
    jne     .Llo_fail
    mov     %ecx, (%rdx)            /* *eq_out = eq */
    lea     2(%rcx), %eax           /* return 2 + eq */
    ret
.Llo_fail:
    xor     %eax, %eax
    ret
.size cti_asm_match_lua_open_bracket, .-cti_asm_match_lua_open_bracket

/* int cti_asm_match_lua_close_bracket(const char *s, int rem, int eq)
 * %rdi = s, %esi = rem, %edx = eq -> %eax = 2 + eq or 0
 */
.globl cti_asm_match_lua_close_bracket
.type cti_asm_match_lua_close_bracket, @function
cti_asm_match_lua_close_bracket:
    lea     2(%rdx), %eax
    cmp     %eax, %esi
    jl      .Llc_fail
    cmpb    $']', (%rdi)
    jne     .Llc_fail
    xor     %ecx, %ecx
.Llc_loop:
    cmp     %edx, %ecx
    jge     .Llc_end
    cmpb    $'=', 1(%rdi, %rcx)
    jne     .Llc_fail
    inc     %ecx
    jmp     .Llc_loop
.Llc_end:
    movslq  %edx, %rcx
    cmpb    $']', 1(%rdi, %rcx)
    jne     .Llc_fail
    lea     2(%rdx), %eax
    ret
.Llc_fail:
    xor     %eax, %eax
    ret
.size cti_asm_match_lua_close_bracket, .-cti_asm_match_lua_close_bracket

/* int cti_asm_scan_ident(const char *s, int rem)
 * Scans an identifier starting at s[0] (alnum or '_'). Returns length.
 */
.globl cti_asm_scan_ident
.type cti_asm_scan_ident, @function
cti_asm_scan_ident:
    xor     %eax, %eax
.Lsi_loop:
    cmp     %esi, %eax
    jge     .Lsi_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $'_' , %ecx
    je      .Lsi_adv
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jb      .Lsi_adv
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jae     .Lsi_done
.Lsi_adv:
    inc     %eax
    jmp     .Lsi_loop
.Lsi_done:
    ret
.size cti_asm_scan_ident, .-cti_asm_scan_ident

/* int cti_asm_scan_number(const char *s, int rem)
 * Scans numeric literal (int, 0xHEX, float, suffixes u/l/f/_). Returns length.
 */
.globl cti_asm_scan_number
.type cti_asm_scan_number, @function
cti_asm_scan_number:
    xor     %eax, %eax
    cmp     $0, %esi
    jle     .Lsn_done
    /* Check 0x / 0X */
    cmp     $2, %esi
    jl      .Lsn_dec
    cmpb    $'0', (%rdi)
    jne     .Lsn_dec
    movzbl  1(%rdi), %ecx
    or      $0x20, %ecx
    cmp     $'x', %ecx
    jne     .Lsn_dec
    mov     $2, %eax
.Lsn_hex:
    cmp     %esi, %eax
    jge     .Lsn_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $'_' , %ecx
    je      .Lsn_hex_adv
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jb      .Lsn_hex_adv
    or      $0x20, %ecx
    lea     -'a'(%rcx), %edx
    cmp     $6, %edx
    jb      .Lsn_hex_adv
    jmp     .Lsn_suf
.Lsn_hex_adv:
    inc     %eax
    jmp     .Lsn_hex
.Lsn_dec:
    cmp     %esi, %eax
    jge     .Lsn_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $'.', %ecx
    je      .Lsn_dec_adv
    cmp     $'_' , %ecx
    je      .Lsn_dec_adv
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jb      .Lsn_dec_adv
    jmp     .Lsn_suf
.Lsn_dec_adv:
    inc     %eax
    jmp     .Lsn_dec
.Lsn_suf:
    cmp     %esi, %eax
    jge     .Lsn_done
    movzbl  (%rdi, %rax), %ecx
    or      $0x20, %ecx
    cmp     $'u', %ecx
    je      .Lsn_suf_adv
    cmp     $'l', %ecx
    je      .Lsn_suf_adv
    cmp     $'f', %ecx
    je      .Lsn_suf_adv
    jmp     .Lsn_done
.Lsn_suf_adv:
    inc     %eax
    jmp     .Lsn_suf
.Lsn_done:
    ret
.size cti_asm_scan_number, .-cti_asm_scan_number

/* int cti_asm_scan_string(const char *s, int rem, unsigned char quote)
 * Scans quoted string starting at s[0] == quote, handling backslash escapes.
 * Returns total byte length including closing quote (or rem if unterminated).
 */
.globl cti_asm_scan_string
.type cti_asm_scan_string, @function
cti_asm_scan_string:
    cmp     $1, %esi
    jl      .Lss_zero
    mov     $1, %eax                /* skip opening quote */
.Lss_loop:
    cmp     %esi, %eax
    jge     .Lss_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $'\\', %ecx
    je      .Lss_esc
    inc     %eax
    cmp     %dl, %cl
    je      .Lss_done
    jmp     .Lss_loop
.Lss_esc:
    add     $2, %eax
    cmp     %esi, %eax
    jle     .Lss_loop
    mov     %esi, %eax
.Lss_done:
    ret
.Lss_zero:
    xor     %eax, %eax
    ret
.size cti_asm_scan_string, .-cti_asm_scan_string

/* void cti_asm_fill_hl(unsigned char *hl, int len, unsigned char val)
 * Fast rep stosb fill for syntax highlight span.
 * %rdi=hl, %esi=len, %edx=val
 */
.globl cti_asm_fill_hl
.type cti_asm_fill_hl, @function
cti_asm_fill_hl:
    test    %esi, %esi
    jle     .Lfhl_done
    movslq  %esi, %rcx
    mov     %dl, %al
    rep stosb
.Lfhl_done:
    ret
.size cti_asm_fill_hl, .-cti_asm_fill_hl

.section .note.GNU-stack,"",@progbits
