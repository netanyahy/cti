/*
 * Pure x86_64 Assembly (System V AMD64 ABI) text buffer & word-motion
 * primitives for cti.
 */

.text

/* void cti_asm_line_insert_bytes(char *buf, int size, int col, const char *src, int len)
 * Shifts buf[col..size] right by len bytes (overlap-safe backward copy),
 * copies src[0..len) into buf[col..col+len), and NUL-terminates at size+len.
 * Caller guarantees capacity >= size + len + 1.
 * %rdi=buf, %esi=size, %edx=col, %rcx=src, %r8d=len
 */
.globl cti_asm_line_insert_bytes
.type cti_asm_line_insert_bytes, @function
cti_asm_line_insert_bytes:
    test    %r8d, %r8d
    jle     .Lins_ret
    /* Backward shift: for (i = size; i >= col; i--) buf[i + len] = buf[i] */
    movslq  %esi, %r9               /* i = size */
    movslq  %edx, %r10              /* col */
    movslq  %r8d, %r11              /* len */
.Lins_shift:
    cmp     %r10, %r9
    jl      .Lins_copy
    movb    (%rdi, %r9), %al
    lea     (%r9, %r11), %rdx
    movb    %al, (%rdi, %rdx)
    dec     %r9
    jmp     .Lins_shift
.Lins_copy:
    /* Forward copy src[0..len) -> buf[col..col+len) */
    xor     %r9, %r9
    lea     (%rdi, %r10), %rdx      /* dst = buf + col */
.Lins_cp_loop:
    cmp     %r11, %r9
    jge     .Lins_term
    movb    (%rcx, %r9), %al
    movb    %al, (%rdx, %r9)
    inc     %r9
    jmp     .Lins_cp_loop
.Lins_term:
    movslq  %esi, %rax
    add     %r11, %rax
    movb    $0, (%rdi, %rax)
.Lins_ret:
    ret
.size cti_asm_line_insert_bytes, .-cti_asm_line_insert_bytes

/* void cti_asm_line_delete_bytes(char *buf, int size, int col, int len)
 * Deletes len bytes at buf[col..col+len) by shifting tail left and NUL-terminating.
 * %rdi=buf, %esi=size, %edx=col, %ecx=len
 */
.globl cti_asm_line_delete_bytes
.type cti_asm_line_delete_bytes, @function
cti_asm_line_delete_bytes:
    test    %ecx, %ecx
    jle     .Ldel_ret
    movslq  %edx, %r8               /* dst_idx = col */
    movslq  %ecx, %r9               /* len */
    lea     (%r8, %r9), %r10        /* src_idx = col + len */
    movslq  %esi, %r11              /* size */
.Ldel_loop:
    cmp     %r11, %r10
    jg      .Ldel_done
    movb    (%rdi, %r10), %al
    movb    %al, (%rdi, %r8)
    inc     %r8
    inc     %r10
    jmp     .Ldel_loop
.Ldel_done:
    sub     %r9, %r11
    js      .Ldel_ret
    movb    $0, (%rdi, %r11)
.Ldel_ret:
    ret
.size cti_asm_line_delete_bytes, .-cti_asm_line_delete_bytes

/* int cti_asm_count_newlines(const char *s, size_t len)
 * Fast newline '\n' counter over raw buffer.
 * %rdi=s, %rsi=len -> %eax=count
 */
.globl cti_asm_count_newlines
.type cti_asm_count_newlines, @function
cti_asm_count_newlines:
    xor     %eax, %eax
    xor     %rcx, %rcx
.Lnl_loop:
    cmp     %rsi, %rcx
    jae     .Lnl_done
    cmpb    $10, (%rdi, %rcx)
    sete    %dl
    movzbl  %dl, %edx
    add     %edx, %eax
    inc     %rcx
    jmp     .Lnl_loop
.Lnl_done:
    ret
.size cti_asm_count_newlines, .-cti_asm_count_newlines

/* int cti_asm_word_left(const char *s, int pos)
 * Scans left from pos to start of previous word (alnum/_).
 */
.globl cti_asm_word_left
.type cti_asm_word_left, @function
cti_asm_word_left:
    mov     %esi, %eax
    test    %eax, %eax
    jle     .Lwl_zero
    /* Skip non-word chars */
.Lwl_skip_nw:
    test    %eax, %eax
    jle     .Lwl_done
    movzbl  -1(%rdi, %rax), %ecx
    cmp     $'_' , %ecx
    je      .Lwl_skip_w
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jb      .Lwl_skip_w
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jb      .Lwl_skip_w
    dec     %eax
    jmp     .Lwl_skip_nw
    /* Skip word chars */
.Lwl_skip_w:
    test    %eax, %eax
    jle     .Lwl_done
    movzbl  -1(%rdi, %rax), %ecx
    cmp     $'_' , %ecx
    je      .Lwl_dec_w
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jb      .Lwl_dec_w
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jae     .Lwl_done
.Lwl_dec_w:
    dec     %eax
    jmp     .Lwl_skip_w
.Lwl_zero:
    xor     %eax, %eax
.Lwl_done:
    ret
.size cti_asm_word_left, .-cti_asm_word_left

/* int cti_asm_word_right(const char *s, int size, int pos)
 * Scans right from pos to start of next word.
 */
.globl cti_asm_word_right
.type cti_asm_word_right, @function
cti_asm_word_right:
    mov     %edx, %eax
    cmp     %esi, %eax
    jge     .Lwr_end
    /* Skip current word chars */
.Lwr_skip_w:
    cmp     %esi, %eax
    jge     .Lwr_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $'_' , %ecx
    je      .Lwr_inc_w
    lea     -'0'(%rcx), %r8d
    cmp     $10, %r8d
    jb      .Lwr_inc_w
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jae     .Lwr_skip_nw
.Lwr_inc_w:
    inc     %eax
    jmp     .Lwr_skip_w
    /* Skip non-word chars */
.Lwr_skip_nw:
    cmp     %esi, %eax
    jge     .Lwr_done
    movzbl  (%rdi, %rax), %ecx
    cmp     $'_' , %ecx
    je      .Lwr_done
    lea     -'0'(%rcx), %r8d
    cmp     $10, %r8d
    jb      .Lwr_done
    or      $0x20, %ecx
    sub     $'a', %ecx
    cmp     $26, %ecx
    jb      .Lwr_done
    inc     %eax
    jmp     .Lwr_skip_nw
.Lwr_end:
    mov     %esi, %eax
.Lwr_done:
    ret
.size cti_asm_word_right, .-cti_asm_word_right

.section .note.GNU-stack,"",@progbits
