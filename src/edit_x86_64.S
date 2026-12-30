/*
 * Pure x86_64 Assembly (System V AMD64 ABI) text editing & transform
 * primitives for cti: case transforms, CRLF->LF strip, tab expansion,
 * trailing-whitespace trim, bracket pairing, and character transforms.
 */

.text

/* void cti_asm_to_upper(char *s, int len) */
.globl cti_asm_to_upper
.type cti_asm_to_upper, @function
cti_asm_to_upper:
    xor     %ecx, %ecx
.Ltu_l:
    cmp     %esi, %ecx
    jge     .Ltu_d
    movzbl  (%rdi, %rcx), %eax
    lea     -'a'(%rax), %edx
    cmp     $26, %edx
    jae     .Ltu_n
    sub     $0x20, %eax
    movb    %al, (%rdi, %rcx)
.Ltu_n:
    inc     %ecx
    jmp     .Ltu_l
.Ltu_d:
    ret
.size cti_asm_to_upper, .-cti_asm_to_upper

/* void cti_asm_to_lower(char *s, int len) */
.globl cti_asm_to_lower
.type cti_asm_to_lower, @function
cti_asm_to_lower:
    xor     %ecx, %ecx
.Ltl_l:
    cmp     %esi, %ecx
    jge     .Ltl_d
    movzbl  (%rdi, %rcx), %eax
    lea     -'A'(%rax), %edx
    cmp     $26, %edx
    jae     .Ltl_n
    add     $0x20, %eax
    movb    %al, (%rdi, %rcx)
.Ltl_n:
    inc     %ecx
    jmp     .Ltl_l
.Ltl_d:
    ret
.size cti_asm_to_lower, .-cti_asm_to_lower

/* void cti_asm_toggle_case(char *s, int len) */
.globl cti_asm_toggle_case
.type cti_asm_toggle_case, @function
cti_asm_toggle_case:
    xor     %ecx, %ecx
.Ltc_l:
    cmp     %esi, %ecx
    jge     .Ltc_d
    movzbl  (%rdi, %rcx), %eax
    lea     -'A'(%rax), %edx
    cmp     $26, %edx
    jb      .Ltc_flip
    lea     -'a'(%rax), %edx
    cmp     $26, %edx
    jae     .Ltc_n
.Ltc_flip:
    xor     $0x20, %eax
    movb    %al, (%rdi, %rcx)
.Ltc_n:
    inc     %ecx
    jmp     .Ltc_l
.Ltc_d:
    ret
.size cti_asm_toggle_case, .-cti_asm_toggle_case

/* void cti_asm_reverse_bytes(char *s, int len) */
.globl cti_asm_reverse_bytes
.type cti_asm_reverse_bytes, @function
cti_asm_reverse_bytes:
    cmp     $2, %esi
    jl      .Lrb_d
    xor     %ecx, %ecx
    lea     -1(%rsi), %edx
.Lrb_l:
    cmp     %edx, %ecx
    jge     .Lrb_d
    movb    (%rdi, %rcx), %al
    movb    (%rdi, %rdx), %r8b
    movb    %r8b, (%rdi, %rcx)
    movb    %al, (%rdi, %rdx)
    inc     %ecx
    dec     %edx
    jmp     .Lrb_l
.Lrb_d:
    ret
.size cti_asm_reverse_bytes, .-cti_asm_reverse_bytes

/* int cti_asm_strip_cr(char *s, int len)
 * In-place removes '\r' bytes before '\n' (or anywhere). Returns new length.
 */
.globl cti_asm_strip_cr
.type cti_asm_strip_cr, @function
cti_asm_strip_cr:
    xor     %eax, %eax              /* w = 0 */
    xor     %ecx, %ecx              /* r = 0 */
.Lsc_l:
    cmp     %esi, %ecx
    jge     .Lsc_d
    movb    (%rdi, %rcx), %dl
    cmp     $13, %dl
    je      .Lsc_skip
    movb    %dl, (%rdi, %rax)
    inc     %eax
.Lsc_skip:
    inc     %ecx
    jmp     .Lsc_l
.Lsc_d:
    movb    $0, (%rdi, %rax)
    ret
.size cti_asm_strip_cr, .-cti_asm_strip_cr

/* int cti_asm_trim_trailing_ws(char *s, int len)
 * Trims trailing ' ' and '\t' in-place and NUL-terminates. Returns new len.
 */
.globl cti_asm_trim_trailing_ws
.type cti_asm_trim_trailing_ws, @function
cti_asm_trim_trailing_ws:
    mov     %esi, %eax
.Ltt_l:
    test    %eax, %eax
    jle     .Ltt_d
    movzbl  -1(%rdi, %rax), %ecx
    cmp     $' ', %ecx
    je      .Ltt_dec
    cmp     $9, %ecx
    jne     .Ltt_d
.Ltt_dec:
    dec     %eax
    jmp     .Ltt_l
.Ltt_d:
    movb    $0, (%rdi, %rax)
    ret
.size cti_asm_trim_trailing_ws, .-cti_asm_trim_trailing_ws

/* int cti_asm_count_char(const char *s, int len, unsigned char ch) */
.globl cti_asm_count_char
.type cti_asm_count_char, @function
cti_asm_count_char:
    xor     %eax, %eax
    xor     %ecx, %ecx
.Lcc_l:
    cmp     %esi, %ecx
    jge     .Lcc_d
    cmpb    %dl, (%rdi, %rcx)
    sete    %r8b
    movzbl  %r8b, %r8d
    add     %r8d, %eax
    inc     %ecx
    jmp     .Lcc_l
.Lcc_d:
    ret
.size cti_asm_count_char, .-cti_asm_count_char

/* int cti_asm_replace_char(char *s, int len, unsigned char from, unsigned char to)
 * Replaces all 'from' with 'to' in s[0..len). Returns replacement count.
 */
.globl cti_asm_replace_char
.type cti_asm_replace_char, @function
cti_asm_replace_char:
    xor     %eax, %eax
    xor     %r8d, %r8d
.Lrc_l:
    cmp     %esi, %r8d
    jge     .Lrc_d
    cmpb    %dl, (%rdi, %r8)
    jne     .Lrc_n
    movb    %cl, (%rdi, %r8)
    inc     %eax
.Lrc_n:
    inc     %r8d
    jmp     .Lrc_l
.Lrc_d:
    ret
.size cti_asm_replace_char, .-cti_asm_replace_char

/* int cti_asm_expand_tabs(const char *src, int slen, char *dst, int dcap, int tab_size)
 * Expands '\t' to spaces up to tab_size stops. Returns bytes written (NUL-terminated if dcap>0).
 * %rdi=src, %esi=slen, %rdx=dst, %ecx=dcap, %r8d=tab_size
 */
.globl cti_asm_expand_tabs
.type cti_asm_expand_tabs, @function
cti_asm_expand_tabs:
    test    %ecx, %ecx
    jle     .Let_zero
    push    %rbx
    dec     %ecx                    /* reserve 1 byte for NUL */
    test    %r8d, %r8d
    jg      .Let_ts_ok
    mov     $4, %r8d
.Let_ts_ok:
    xor     %r9d, %r9d              /* si = 0 */
    xor     %r10d, %r10d            /* di = 0 */
    mov     %rdx, %rbx              /* save dst */
.Let_loop:
    cmp     %esi, %r9d
    jge     .Let_done
    cmp     %ecx, %r10d
    jge     .Let_done
    movzbl  (%rdi, %r9), %r11d
    cmp     $9, %r11d
    jne     .Let_plain
    mov     %r10d, %eax
    cdq
    idiv    %r8d                    /* %edx = di % ts */
    mov     %r8d, %eax
    sub     %edx, %eax              /* spaces = ts - (di % ts) */
.Let_sp:
    test    %eax, %eax
    jle     .Let_next
    cmp     %ecx, %r10d
    jge     .Let_done
    movb    $' ', (%rbx, %r10)
    inc     %r10d
    dec     %eax
    jmp     .Let_sp
.Let_plain:
    movb    %r11b, (%rbx, %r10)
    inc     %r10d
.Let_next:
    inc     %r9d
    jmp     .Let_loop
.Let_done:
    movb    $0, (%rbx, %r10)
    mov     %r10d, %eax
    pop     %rbx
    ret
.Let_zero:
    xor     %eax, %eax
    ret
.size cti_asm_expand_tabs, .-cti_asm_expand_tabs

/* int cti_asm_bracket_match_dir(unsigned char c, unsigned char *partner)
 * Returns +1 for '(', '[', '{'; -1 for ')', ']', '}'; 0 otherwise.
 * Writes matching bracket to *partner if non-NULL.
 */
.globl cti_asm_bracket_match_dir
.type cti_asm_bracket_match_dir, @function
cti_asm_bracket_match_dir:
    movzbl  %dil, %ecx
    cmp     $'(', %ecx
    je      .Lbm_lp
    cmp     $')', %ecx
    je      .Lbm_rp
    cmp     $'[', %ecx
    je      .Lbm_lb
    cmp     $']', %ecx
    je      .Lbm_rb
    cmp     $'{', %ecx
    je      .Lbm_lc
    cmp     $'}', %ecx
    je      .Lbm_rc
    xor     %eax, %eax
    ret
.Lbm_lp:
    mov     $')', %dl
    mov     $1, %eax
    jmp     .Lbm_store
.Lbm_rp:
    mov     $'(', %dl
    mov     $-1, %eax
    jmp     .Lbm_store
.Lbm_lb:
    mov     $']', %dl
    mov     $1, %eax
    jmp     .Lbm_store
.Lbm_rb:
    mov     $'[', %dl
    mov     $-1, %eax
    jmp     .Lbm_store
.Lbm_lc:
    mov     $'}', %dl
    mov     $1, %eax
    jmp     .Lbm_store
.Lbm_rc:
    mov     $'{', %dl
    mov     $-1, %eax
.Lbm_store:
    test    %rsi, %rsi
    jz      .Lbm_ret
    movb    %dl, (%rsi)
.Lbm_ret:
    ret
.size cti_asm_bracket_match_dir, .-cti_asm_bracket_match_dir

.section .note.GNU-stack,"",@progbits
