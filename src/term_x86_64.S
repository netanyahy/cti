/*
 * Pure x86_64 Assembly (System V AMD64 ABI) terminal ANSI RGB formatter
 * and JSON whitespace skipper for cti.
 */

.text

/* Helper: emit unsigned byte 0..255 in %eax as 1..3 ASCII digits to (%r9),
 * advancing %r9. Clobbers %eax, %edx, %r10d, %r11d.
 */
.Lemit_u8:
    cmp     $100, %eax
    jb      .Lu8_lt100
    /* 100..255: fast division by 100 via multiply-shift (q = (x * 5243) >> 19) */
    mov     %eax, %r10d
    imul    $5243, %eax, %edx
    shr     $19, %edx               /* hundreds = 1 or 2 */
    lea     '0'(%rdx), %r11d
    mov     %r11b, (%r9)
    inc     %r9
    imul    $100, %edx, %edx
    sub     %edx, %r10d             /* rem 0..99 */
    /* tens = (rem * 205) >> 11 */
    imul    $205, %r10d, %edx
    shr     $11, %edx
    lea     '0'(%rdx), %r11d
    mov     %r11b, (%r9)
    inc     %r9
    imul    $10, %edx, %edx
    sub     %edx, %r10d             /* ones */
    lea     '0'(%r10), %r11d
    mov     %r11b, (%r9)
    inc     %r9
    ret
.Lu8_lt100:
    cmp     $10, %eax
    jb      .Lu8_lt10
    mov     %eax, %r10d
    imul    $205, %eax, %edx
    shr     $11, %edx
    lea     '0'(%rdx), %r11d
    mov     %r11b, (%r9)
    inc     %r9
    imul    $10, %edx, %edx
    sub     %edx, %r10d
    lea     '0'(%r10), %r11d
    mov     %r11b, (%r9)
    inc     %r9
    ret
.Lu8_lt10:
    add     $'0', %eax
    mov     %al, (%r9)
    inc     %r9
    ret

/* int cti_asm_fmt_rgb(char *dst, int is_bg, unsigned char r, unsigned char g, unsigned char b)
 * Formats "\x1b[38;2;R;G;Bm" (or 48 if is_bg != 0) into dst (at least 24 bytes).
 * %rdi = dst, %esi = is_bg, %edx = r, %ecx = g, %r8d = b -> %eax = length
 */
.globl cti_asm_fmt_rgb
.type cti_asm_fmt_rgb, @function
cti_asm_fmt_rgb:
    mov     %rdi, %r9               /* cursor = dst */
    movzbl  %dl, %eax               /* save r in %eax first? wait, save r in %edi? no keep dst in %rdi */
    movb    $0x1b, (%r9)
    movb    $'[', 1(%r9)
    test    %esi, %esi
    jnz     .Lrgb_bg
    movb    $'3', 2(%r9)
    jmp     .Lrgb_hdr
.Lrgb_bg:
    movb    $'4', 2(%r9)
.Lrgb_hdr:
    movb    $'8', 3(%r9)
    movb    $';', 4(%r9)
    movb    $'2', 5(%r9)
    movb    $';', 6(%r9)
    add     $7, %r9

    /* Emit R (%eax already = r) */
    call    .Lemit_u8
    movb    $';', (%r9)
    inc     %r9

    /* Emit G (%ecx) */
    movzbl  %cl, %eax
    call    .Lemit_u8
    movb    $';', (%r9)
    inc     %r9

    /* Emit B (%r8d) */
    movzbl  %r8b, %eax
    call    .Lemit_u8
    movb    $'m', (%r9)
    inc     %r9

    mov     %r9, %rax
    sub     %rdi, %rax
    ret
.size cti_asm_fmt_rgb, .-cti_asm_fmt_rgb

/* const char *cti_asm_skip_ws(const char *s)
 * Skips ASCII whitespace (' ', '\t', '\r', '\n') and returns updated pointer.
 * %rdi = s -> %rax = first non-whitespace byte pointer
 */
.globl cti_asm_skip_ws
.type cti_asm_skip_ws, @function
cti_asm_skip_ws:
    mov     %rdi, %rax
.Lws_loop:
    movzbl  (%rax), %ecx
    cmp     $' ', %ecx
    je      .Lws_adv
    sub     $9, %ecx                /* '\t'=9, '\n'=10, '\v'=11, '\f'=12, '\r'=13 */
    cmp     $5, %ecx
    jae     .Lws_done
.Lws_adv:
    inc     %rax
    jmp     .Lws_loop
.Lws_done:
    ret
.size cti_asm_skip_ws, .-cti_asm_skip_ws

/* int cti_asm_fmt_u32(char *dst, unsigned int v)
 * Formats unsigned 32-bit integer as decimal ASCII into dst. Returns length.
 * %rdi = dst, %esi = v -> %eax = length
 */
.globl cti_asm_fmt_u32
.type cti_asm_fmt_u32, @function
cti_asm_fmt_u32:
    test    %esi, %esi
    jnz     .Lfu_nz
    movb    $'0', (%rdi)
    mov     $1, %eax
    ret
.Lfu_nz:
    sub     $16, %rsp
    xor     %ecx, %ecx              /* count = 0 */
    mov     %esi, %eax
    mov     $10, %r8d
.Lfu_div:
    xor     %edx, %edx
    div     %r8d                    /* eax = q, edx = rem */
    add     $'0', %dl
    mov     %dl, (%rsp, %rcx)
    inc     %ecx
    test    %eax, %eax
    jnz     .Lfu_div
    /* Reverse copy from stack to dst */
    mov     %ecx, %eax              /* return len */
    xor     %r9d, %r9d
.Lfu_rev:
    dec     %ecx
    movb    (%rsp, %rcx), %dl
    movb    %dl, (%rdi, %r9)
    inc     %r9d
    test    %ecx, %ecx
    jnz     .Lfu_rev
    add     $16, %rsp
    ret
.size cti_asm_fmt_u32, .-cti_asm_fmt_u32

/* int cti_asm_fmt_cursor(char *dst, int row, int col)
 * Formats "\x1b[row;colH" into dst (at least 24 bytes). Returns byte length.
 * %rdi = dst, %esi = row, %edx = col -> %eax = length
 */
.globl cti_asm_fmt_cursor
.type cti_asm_fmt_cursor, @function
cti_asm_fmt_cursor:
    push    %rbx
    push    %r12
    push    %r13
    mov     %rdi, %rbx              /* base dst */
    mov     %edx, %r12d             /* save col */
    movb    $0x1b, (%rdi)
    movb    $'[', 1(%rdi)
    lea     2(%rdi), %r13           /* cursor = dst + 2 */
    mov     %r13, %rdi
    /* %esi already = row */
    call    cti_asm_fmt_u32
    add     %rax, %r13
    movb    $';', (%r13)
    inc     %r13
    mov     %r13, %rdi
    mov     %r12d, %esi
    call    cti_asm_fmt_u32
    add     %rax, %r13
    movb    $'H', (%r13)
    inc     %r13
    mov     %r13, %rax
    sub     %rbx, %rax
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size cti_asm_fmt_cursor, .-cti_asm_fmt_cursor

.section .note.GNU-stack,"",@progbits
