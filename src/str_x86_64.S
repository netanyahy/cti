/*
 * Pure x86_64 Assembly (System V AMD64 ABI) string, search, config,
 * hashing, and JSON escaping primitives for cti.
 */

.text

/* int cti_asm_str_eq_ci(const char *a, const char *b)
 * Case-insensitive ASCII string equality. Returns 1 if equal, 0 otherwise.
 */
.globl cti_asm_str_eq_ci
.type cti_asm_str_eq_ci, @function
cti_asm_str_eq_ci:
.Leq_loop:
    movzbl  (%rdi), %eax
    movzbl  (%rsi), %ecx
    /* fold A..Z -> a..z */
    lea     -'A'(%rax), %edx
    cmp     $26, %edx
    jae     .Leq_a_ok
    or      $0x20, %eax
.Leq_a_ok:
    lea     -'A'(%rcx), %edx
    cmp     $26, %edx
    jae     .Leq_b_ok
    or      $0x20, %ecx
.Leq_b_ok:
    cmp     %ecx, %eax
    jne     .Leq_no
    test    %eax, %eax
    jz      .Leq_yes
    inc     %rdi
    inc     %rsi
    jmp     .Leq_loop
.Leq_yes:
    mov     $1, %eax
    ret
.Leq_no:
    xor     %eax, %eax
    ret
.size cti_asm_str_eq_ci, .-cti_asm_str_eq_ci

/* int cti_asm_str_starts_ci(const char *s, const char *prefix)
 * Case-insensitive ASCII prefix check. Returns 1 if s starts with prefix.
 */
.globl cti_asm_str_starts_ci
.type cti_asm_str_starts_ci, @function
cti_asm_str_starts_ci:
.Lsp_loop:
    movzbl  (%rsi), %ecx
    test    %ecx, %ecx
    jz      .Lsp_yes
    movzbl  (%rdi), %eax
    test    %eax, %eax
    jz      .Lsp_no
    lea     -'A'(%rax), %edx
    cmp     $26, %edx
    jae     .Lsp_a_ok
    or      $0x20, %eax
.Lsp_a_ok:
    lea     -'A'(%rcx), %edx
    cmp     $26, %edx
    jae     .Lsp_b_ok
    or      $0x20, %ecx
.Lsp_b_ok:
    cmp     %ecx, %eax
    jne     .Lsp_no
    inc     %rdi
    inc     %rsi
    jmp     .Lsp_loop
.Lsp_yes:
    mov     $1, %eax
    ret
.Lsp_no:
    xor     %eax, %eax
    ret
.size cti_asm_str_starts_ci, .-cti_asm_str_starts_ci

/* int cti_asm_str_find(const char *hay, int hlen, const char *needle, int nlen)
 * Substring search. Returns byte offset or -1 if not found.
 * %rdi=hay, %esi=hlen, %rdx=needle, %ecx=nlen
 */
.globl cti_asm_str_find
.type cti_asm_str_find, @function
cti_asm_str_find:
    test    %ecx, %ecx
    jle     .Lsf_zero
    cmp     %esi, %ecx
    jg      .Lsf_notfound
    mov     %esi, %r8d
    sub     %ecx, %r8d              /* limit = hlen - nlen */
    movzbl  (%rdx), %r9d            /* first byte of needle */
    xor     %eax, %eax              /* pos = 0 */
.Lsf_outer:
    cmp     %r8d, %eax
    jg      .Lsf_notfound
    movzbl  (%rdi, %rax), %r10d
    cmp     %r9d, %r10d
    jne     .Lsf_next
    mov     $1, %r11d               /* k = 1 */
.Lsf_inner:
    cmp     %ecx, %r11d
    jge     .Lsf_found
    lea     (%rax, %r11), %rsi
    movzbl  (%rdi, %rsi), %r10d
    cmpb    (%rdx, %r11), %r10b
    jne     .Lsf_next
    inc     %r11d
    jmp     .Lsf_inner
.Lsf_next:
    inc     %eax
    jmp     .Lsf_outer
.Lsf_zero:
    xor     %eax, %eax
.Lsf_found:
    ret
.Lsf_notfound:
    mov     $-1, %eax
    ret
.size cti_asm_str_find, .-cti_asm_str_find

/* int cti_asm_str_find_ci(const char *hay, int hlen, const char *needle, int nlen)
 * Case-insensitive ASCII substring search. Returns byte offset or -1.
 */
.globl cti_asm_str_find_ci
.type cti_asm_str_find_ci, @function
cti_asm_str_find_ci:
    test    %ecx, %ecx
    jle     .Lsfci_zero
    cmp     %esi, %ecx
    jg      .Lsfci_notfound
    push    %rbx
    mov     %esi, %r8d
    sub     %ecx, %r8d              /* limit = hlen - nlen */
    xor     %eax, %eax              /* pos = 0 */
.Lsfci_outer:
    cmp     %r8d, %eax
    jg      .Lsfci_fail
    xor     %r11d, %r11d            /* k = 0 */
.Lsfci_inner:
    cmp     %ecx, %r11d
    jge     .Lsfci_ok
    lea     (%rax, %r11), %rsi
    movzbl  (%rdi, %rsi), %r9d
    movzbl  (%rdx, %r11), %r10d
    lea     -'A'(%r9), %ebx
    cmp     $26, %ebx
    jae     .Lsfci_h_ok
    or      $0x20, %r9d
.Lsfci_h_ok:
    lea     -'A'(%r10), %ebx
    cmp     $26, %ebx
    jae     .Lsfci_n_ok
    or      $0x20, %r10d
.Lsfci_n_ok:
    cmp     %r10d, %r9d
    jne     .Lsfci_next
    inc     %r11d
    jmp     .Lsfci_inner
.Lsfci_next:
    inc     %eax
    jmp     .Lsfci_outer
.Lsfci_ok:
    pop     %rbx
    ret
.Lsfci_fail:
    pop     %rbx
.Lsfci_notfound:
    mov     $-1, %eax
    ret
.Lsfci_zero:
    xor     %eax, %eax
    ret
.size cti_asm_str_find_ci, .-cti_asm_str_find_ci

/* int cti_asm_has_ext(const char *fn, const char *ext)
 * Returns 1 if NUL-terminated fn ends with ext, else 0.
 */
.globl cti_asm_has_ext
.type cti_asm_has_ext, @function
cti_asm_has_ext:
    test    %rdi, %rdi
    jz      .Lhe_no
    test    %rsi, %rsi
    jz      .Lhe_no
    xor     %rcx, %rcx              /* fn_len */
.Lhe_len1:
    cmpb    $0, (%rdi, %rcx)
    je      .Lhe_len1_done
    inc     %rcx
    jmp     .Lhe_len1
.Lhe_len1_done:
    xor     %rdx, %rdx              /* ext_len */
.Lhe_len2:
    cmpb    $0, (%rsi, %rdx)
    je      .Lhe_len2_done
    inc     %rdx
    jmp     .Lhe_len2
.Lhe_len2_done:
    cmp     %rdx, %rcx
    jb      .Lhe_no
    sub     %rdx, %rcx
    add     %rcx, %rdi              /* rdi = fn + (fn_len - ext_len) */
    xor     %rcx, %rcx
.Lhe_cmp:
    cmp     %rdx, %rcx
    je      .Lhe_yes
    movzbl  (%rdi, %rcx), %eax
    cmpb    (%rsi, %rcx), %al
    jne     .Lhe_no
    inc     %rcx
    jmp     .Lhe_cmp
.Lhe_yes:
    mov     $1, %eax
    ret
.Lhe_no:
    xor     %eax, %eax
    ret
.size cti_asm_has_ext, .-cti_asm_has_ext

/* char *cti_asm_trim_ws(char *s)
 * Trims leading and trailing ASCII whitespace in-place. Returns new start pointer.
 */
.globl cti_asm_trim_ws
.type cti_asm_trim_ws, @function
cti_asm_trim_ws:
    mov     %rdi, %rax
.Ltw_lead:
    movzbl  (%rax), %ecx
    test    %ecx, %ecx
    jz      .Ltw_done
    cmp     $' ', %ecx
    je      .Ltw_lead_adv
    sub     $9, %ecx
    cmp     $5, %ecx
    jae     .Ltw_lead_done
.Ltw_lead_adv:
    inc     %rax
    jmp     .Ltw_lead
.Ltw_lead_done:
    /* find end */
    mov     %rax, %rdx
.Ltw_end:
    cmpb    $0, (%rdx)
    je      .Ltw_trail
    inc     %rdx
    jmp     .Ltw_end
.Ltw_trail:
    cmp     %rax, %rdx
    jbe     .Ltw_done
    movzbl  -1(%rdx), %ecx
    cmp     $' ', %ecx
    je      .Ltw_chop
    sub     $9, %ecx
    cmp     $5, %ecx
    jae     .Ltw_done
.Ltw_chop:
    dec     %rdx
    movb    $0, (%rdx)
    jmp     .Ltw_trail
.Ltw_done:
    ret
.size cti_asm_trim_ws, .-cti_asm_trim_ws

/* int cti_asm_parse_bool(const char *v)
 * Returns 1 for "1", "true", "yes", "on" (exact), else 0.
 */
.globl cti_asm_parse_bool
.type cti_asm_parse_bool, @function
cti_asm_parse_bool:
    test    %rdi, %rdi
    jz      .Lpb_no
    movzbl  (%rdi), %eax
    cmp     $'1', %eax
    je      .Lpb_one
    cmp     $'t', %eax
    je      .Lpb_true
    cmp     $'y', %eax
    je      .Lpb_yes
    cmp     $'o', %eax
    je      .Lpb_on
.Lpb_no:
    xor     %eax, %eax
    ret
.Lpb_one:
    cmpb    $0, 1(%rdi)
    jne     .Lpb_no
    mov     $1, %eax
    ret
.Lpb_on:
    cmpb    $'n', 1(%rdi)
    jne     .Lpb_no
    cmpb    $0, 2(%rdi)
    jne     .Lpb_no
    mov     $1, %eax
    ret
.Lpb_yes:
    cmpb    $'e', 1(%rdi)
    jne     .Lpb_no
    cmpb    $'s', 2(%rdi)
    jne     .Lpb_no
    cmpb    $0, 3(%rdi)
    jne     .Lpb_no
    mov     $1, %eax
    ret
.Lpb_true:
    cmpb    $'r', 1(%rdi)
    jne     .Lpb_no
    cmpb    $'u', 2(%rdi)
    jne     .Lpb_no
    cmpb    $'e', 3(%rdi)
    jne     .Lpb_no
    cmpb    $0, 4(%rdi)
    jne     .Lpb_no
    mov     $1, %eax
    ret
.size cti_asm_parse_bool, .-cti_asm_parse_bool

/* void cti_asm_json_escape_buf(const char *src, char *dst, size_t dst_sz)
 * Escapes '"', '\\', control chars for JSON string payload (used by discord_rpc).
 * %rdi=src, %rsi=dst, %rdx=dst_sz
 */
.globl cti_asm_json_escape_buf
.type cti_asm_json_escape_buf, @function
cti_asm_json_escape_buf:
    test    %rdx, %rdx
    jz      .Lje_ret
    xor     %rcx, %rcx              /* j = 0 */
    test    %rdi, %rdi
    jz      .Lje_term
.Lje_loop:
    movzbl  (%rdi), %eax
    test    %eax, %eax
    jz      .Lje_term
    lea     2(%rcx), %r8
    cmp     %rdx, %r8
    jae     .Lje_term
    cmp     $'"', %eax
    je      .Lje_esc
    cmp     $'\\', %eax
    je      .Lje_esc
    cmp     $10, %eax               /* '\n' */
    je      .Lje_sp
    cmp     $13, %eax               /* '\r' */
    je      .Lje_sp
    cmp     $9, %eax                /* '\t' */
    je      .Lje_sp
    cmp     $0x20, %eax
    jb      .Lje_next
    mov     %al, (%rsi, %rcx)
    inc     %rcx
    jmp     .Lje_next
.Lje_sp:
    movb    $' ', (%rsi, %rcx)
    inc     %rcx
    jmp     .Lje_next
.Lje_esc:
    movb    $'\\', (%rsi, %rcx)
    mov     %al, 1(%rsi, %rcx)
    add     $2, %rcx
.Lje_next:
    inc     %rdi
    jmp     .Lje_loop
.Lje_term:
    movb    $0, (%rsi, %rcx)
.Lje_ret:
    ret
.size cti_asm_json_escape_buf, .-cti_asm_json_escape_buf

/* uint64_t cti_asm_fnv1a_64(const char *s, size_t len)
 * 64-bit FNV-1a hash in pure x86_64 assembly.
 */
.globl cti_asm_fnv1a_64
.type cti_asm_fnv1a_64, @function
cti_asm_fnv1a_64:
    movabs  $0xcbf29ce484222325, %rax
    movabs  $0x100000001b3, %r8
    xor     %rcx, %rcx
.Lfnv_loop:
    cmp     %rsi, %rcx
    jae     .Lfnv_done
    movzbl  (%rdi, %rcx), %edx
    xor     %rdx, %rax
    imul    %r8, %rax
    inc     %rcx
    jmp     .Lfnv_loop
.Lfnv_done:
    ret
.size cti_asm_fnv1a_64, .-cti_asm_fnv1a_64

/* int cti_asm_count_indent(const char *s, int len)
 * Counts leading ' ' and '\t' bytes in s[0..len).
 */
.globl cti_asm_count_indent
.type cti_asm_count_indent, @function
cti_asm_count_indent:
    xor     %eax, %eax
.Lci_loop:
    cmp     %esi, %eax
    jge     .Lci_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $' ', %ecx
    je      .Lci_adv
    cmp     $9, %ecx
    jne     .Lci_done
.Lci_adv:
    inc     %eax
    jmp     .Lci_loop
.Lci_done:
    ret
.size cti_asm_count_indent, .-cti_asm_count_indent

/* int cti_asm_memrchr_byte(const char *s, int len, unsigned char c)
 * Reverse search for byte c in s[0..len). Returns index or -1.
 */
.globl cti_asm_memrchr_byte
.type cti_asm_memrchr_byte, @function
cti_asm_memrchr_byte:
    mov     %esi, %eax
    dec     %eax
.Lmr_loop:
    test    %eax, %eax
    js      .Lmr_none
    movzbl  (%rdi, %rax), %ecx
    cmp     %dl, %cl
    je      .Lmr_found
    dec     %eax
    jmp     .Lmr_loop
.Lmr_none:
    mov     $-1, %eax
.Lmr_found:
    ret
.size cti_asm_memrchr_byte, .-cti_asm_memrchr_byte

.section .note.GNU-stack,"",@progbits
