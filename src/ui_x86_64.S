/*
 * Pure x86_64 Assembly (System V AMD64 ABI) TUI rendering & layout
 * primitives for cti.
 */

.text

/* int cti_asm_min_i32(int a, int b) */
.globl cti_asm_min_i32
.type cti_asm_min_i32, @function
cti_asm_min_i32:
    mov     %edi, %eax
    cmp     %esi, %edi
    cmovg   %esi, %eax
    ret
.size cti_asm_min_i32, .-cti_asm_min_i32

/* int cti_asm_max_i32(int a, int b) */
.globl cti_asm_max_i32
.type cti_asm_max_i32, @function
cti_asm_max_i32:
    mov     %edi, %eax
    cmp     %esi, %edi
    cmovl   %esi, %eax
    ret
.size cti_asm_max_i32, .-cti_asm_max_i32

/* int cti_asm_clamp_i32(int val, int lo, int hi) */
.globl cti_asm_clamp_i32
.type cti_asm_clamp_i32, @function
cti_asm_clamp_i32:
    mov     %edi, %eax
    cmp     %esi, %eax
    cmovl   %esi, %eax
    cmp     %edx, %eax
    cmovg   %edx, %eax
    ret
.size cti_asm_clamp_i32, .-cti_asm_clamp_i32

/* int cti_asm_color_eq(uint32_t a, uint32_t b) */
.globl cti_asm_color_eq
.type cti_asm_color_eq, @function
cti_asm_color_eq:
    xor     %eax, %eax
    cmp     %esi, %edi
    sete    %al
    ret
.size cti_asm_color_eq, .-cti_asm_color_eq

/* void cti_asm_pad_spaces(char *dst, int count) */
.globl cti_asm_pad_spaces
.type cti_asm_pad_spaces, @function
cti_asm_pad_spaces:
    test    %esi, %esi
    jle     .Lps_done
    movslq  %esi, %rcx
    mov     $' ', %al
    rep stosb
.Lps_done:
    ret
.size cti_asm_pad_spaces, .-cti_asm_pad_spaces

/* int cti_asm_draw_hline(char *dst, int count, const char *utf8_ch, int ch_len)
 * Repeats utf8_ch[0..ch_len) count times into dst. Returns total bytes written.
 * %rdi=dst, %esi=count, %rdx=utf8_ch, %ecx=ch_len
 */
.globl cti_asm_draw_hline
.type cti_asm_draw_hline, @function
cti_asm_draw_hline:
    xor     %eax, %eax
    test    %esi, %esi
    jle     .Lhl_done
    test    %ecx, %ecx
    jle     .Lhl_done
    mov     %rdi, %r8               /* cursor = dst */
.Lhl_outer:
    xor     %r9d, %r9d
.Lhl_inner:
    cmp     %ecx, %r9d
    jge     .Lhl_next
    movb    (%rdx, %r9), %r10b
    movb    %r10b, (%r8)
    inc     %r8
    inc     %r9d
    jmp     .Lhl_inner
.Lhl_next:
    dec     %esi
    jnz     .Lhl_outer
    mov     %r8, %rax
    sub     %rdi, %rax
.Lhl_done:
    ret
.size cti_asm_draw_hline, .-cti_asm_draw_hline

/* int cti_asm_fmt_gutter(char *dst, int num, int width)
 * Right-aligns num in width columns (minimum 1) followed by a space.
 * Returns total bytes written (max(digits, width) + 1).
 * %rdi=dst, %esi=num, %edx=width
 */
.globl cti_asm_fmt_gutter
.type cti_asm_fmt_gutter, @function
cti_asm_fmt_gutter:
    push    %rbx
    push    %r12
    push    %r13
    sub     $24, %rsp
    mov     %rdi, %rbx              /* dst */
    mov     %edx, %r12d             /* width */
    /* Format digits into stack buffer */
    lea     (%rsp), %rdi
    test    %esi, %esi
    jns     .Lfg_pos
    neg     %esi
.Lfg_pos:
    call    cti_asm_fmt_u32         /* %eax = dlen */
    mov     %eax, %r13d             /* dlen */
    mov     %r12d, %ecx
    sub     %r13d, %ecx             /* pad = width - dlen */
    mov     %rbx, %r8               /* cursor */
.Lfg_pad:
    test    %ecx, %ecx
    jle     .Lfg_copy
    movb    $' ', (%r8)
    inc     %r8
    dec     %ecx
    jmp     .Lfg_pad
.Lfg_copy:
    xor     %ecx, %ecx
.Lfg_cp_loop:
    cmp     %r13d, %ecx
    jge     .Lfg_space
    movb    (%rsp, %rcx), %al
    movb    %al, (%r8)
    inc     %r8
    inc     %ecx
    jmp     .Lfg_cp_loop
.Lfg_space:
    movb    $' ', (%r8)
    inc     %r8
    mov     %r8, %rax
    sub     %rbx, %rax
    add     $24, %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size cti_asm_fmt_gutter, .-cti_asm_fmt_gutter

/* int cti_asm_fmt_status_pos(char *dst, int row, int col, int pct)
 * Formats "row:col (pct%)" into dst. Returns length.
 * %rdi=dst, %esi=row, %edx=col, %ecx=pct
 */
.globl cti_asm_fmt_status_pos
.type cti_asm_fmt_status_pos, @function
cti_asm_fmt_status_pos:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    mov     %rdi, %rbx              /* base dst */
    mov     %edx, %r12d             /* col */
    mov     %ecx, %r13d             /* pct */
    mov     %rdi, %r14              /* cursor */

    call    cti_asm_fmt_u32
    add     %rax, %r14
    movb    $':', (%r14)
    inc     %r14

    mov     %r14, %rdi
    mov     %r12d, %esi
    call    cti_asm_fmt_u32
    add     %rax, %r14
    movb    $' ', (%r14)
    movb    $'(', 1(%r14)
    add     $2, %r14

    mov     %r14, %rdi
    mov     %r13d, %esi
    call    cti_asm_fmt_u32
    add     %rax, %r14
    movb    $'%', (%r14)
    movb    $')', 1(%r14)
    add     $2, %r14

    mov     %r14, %rax
    sub     %rbx, %rax
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size cti_asm_fmt_status_pos, .-cti_asm_fmt_status_pos

/* int cti_asm_truncate_utf8(const char *s, int bytes, int max_cols, int *out_cols)
 * Computes maximum byte prefix of s[0..bytes) that fits in max_cols columns.
 * Writes display column width into *out_cols (if non-NULL). Returns byte count.
 * %rdi=s, %esi=bytes, %edx=max_cols, %rcx=out_cols
 */
.globl cti_asm_truncate_utf8
.type cti_asm_truncate_utf8, @function
cti_asm_truncate_utf8:
    xor     %r8d, %r8d              /* byte_idx = 0 */
    xor     %r9d, %r9d              /* cols = 0 */
.Ltu_loop:
    cmp     %esi, %r8d
    jge     .Ltu_done
    movslq  %r8d, %rax
    movzbl  (%rdi, %rax), %r10d
    cmp     $0x80, %r10d
    jb      .Ltu_c1
    mov     %r10d, %eax
    and     $0xE0, %eax
    cmp     $0xC0, %eax
    je      .Ltu_c2
    mov     %r10d, %eax
    and     $0xF0, %eax
    cmp     $0xE0, %eax
    je      .Ltu_c3
    mov     %r10d, %eax
    and     $0xF8, %eax
    cmp     $0xF0, %eax
    je      .Ltu_c4
.Ltu_c1:
    mov     $1, %r11d
    mov     $1, %eax
    jmp     .Ltu_step
.Ltu_c2:
    mov     $2, %r11d
    mov     $1, %eax
    jmp     .Ltu_step
.Ltu_c3:
    mov     $3, %r11d
    mov     $1, %eax
    jmp     .Ltu_step
.Ltu_c4:
    mov     $4, %r11d
    mov     $2, %eax                /* 4-byte emoji = 2 cols */
.Ltu_step:
    add     %r9d, %eax              /* next_cols = cols + cw */
    cmp     %edx, %eax
    jg      .Ltu_done
    mov     %eax, %r9d
    add     %r11d, %r8d
    cmp     %esi, %r8d
    jle     .Ltu_loop
    mov     %esi, %r8d
.Ltu_done:
    test    %rcx, %rcx
    jz      .Ltu_ret
    mov     %r9d, (%rcx)
.Ltu_ret:
    mov     %r8d, %eax
    ret
.size cti_asm_truncate_utf8, .-cti_asm_truncate_utf8

.section .note.GNU-stack,"",@progbits
