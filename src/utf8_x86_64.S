/*
 * Pure x86_64 Assembly (System V AMD64 ABI) UTF-8 hot-path primitives for cti.
 * Leaf functions: zero stack frame, zero callee-saved register clobbers.
 */

.text

/* int utf8_char_len(unsigned char c)
 * %edi = c -> %eax = 1..4
 */
.globl utf8_char_len
.type utf8_char_len, @function
utf8_char_len:
    movzbl  %dil, %ecx
    cmp     $0x80, %ecx
    jb      .Lcl1
    mov     %ecx, %eax
    and     $0xE0, %eax
    cmp     $0xC0, %eax
    je      .Lcl2
    mov     %ecx, %eax
    and     $0xF0, %eax
    cmp     $0xE0, %eax
    je      .Lcl3
    mov     %ecx, %eax
    and     $0xF8, %eax
    cmp     $0xF0, %eax
    je      .Lcl4
.Lcl1:
    mov     $1, %eax
    ret
.Lcl2:
    mov     $2, %eax
    ret
.Lcl3:
    mov     $3, %eax
    ret
.Lcl4:
    mov     $4, %eax
    ret
.size utf8_char_len, .-utf8_char_len

/* int utf8_prev_idx(const char *s, int pos)
 * %rdi = s, %esi = pos -> %eax = previous UTF-8 codepoint byte index
 */
.globl utf8_prev_idx
.type utf8_prev_idx, @function
utf8_prev_idx:
    test    %esi, %esi
    jle     .Lprev_zero
    lea     -1(%esi), %eax
.Lprev_loop:
    test    %eax, %eax
    jle     .Lprev_done
    movslq  %eax, %rcx
    movzbl  (%rdi, %rcx), %edx
    and     $0xC0, %edx
    cmp     $0x80, %edx
    jne     .Lprev_done
    dec     %eax
    jmp     .Lprev_loop
.Lprev_zero:
    xor     %eax, %eax
.Lprev_done:
    ret
.size utf8_prev_idx, .-utf8_prev_idx

/* int utf8_next_idx(const char *s, int size, int pos)
 * %rdi = s, %esi = size, %edx = pos -> %eax = next UTF-8 codepoint byte index
 */
.globl utf8_next_idx
.type utf8_next_idx, @function
utf8_next_idx:
    cmp     %esi, %edx
    jge     .Lnext_end
    movslq  %edx, %rcx
    movzbl  (%rdi, %rcx), %ecx
    cmp     $0x80, %ecx
    jb      .Ln1
    mov     %ecx, %r8d
    and     $0xE0, %r8d
    cmp     $0xC0, %r8d
    je      .Ln2
    mov     %ecx, %r8d
    and     $0xF0, %r8d
    cmp     $0xE0, %r8d
    je      .Ln3
    mov     %ecx, %r8d
    and     $0xF8, %r8d
    cmp     $0xF0, %r8d
    je      .Ln4
.Ln1:
    mov     $1, %eax
    jmp     .Ln_add
.Ln2:
    mov     $2, %eax
    jmp     .Ln_add
.Ln3:
    mov     $3, %eax
    jmp     .Ln_add
.Ln4:
    mov     $4, %eax
.Ln_add:
    add     %edx, %eax
    cmp     %esi, %eax
    jg      .Lnext_end
    ret
.Lnext_end:
    mov     %esi, %eax
    ret
.size utf8_next_idx, .-utf8_next_idx

/* int cti_asm_utf8_str_width(const char *s, int bytes, int tab_size)
 * %rdi = s, %esi = bytes, %edx = tab_size -> %eax = display column width
 */
.globl cti_asm_utf8_str_width
.type cti_asm_utf8_str_width, @function
cti_asm_utf8_str_width:
    xor     %r8d, %r8d              /* w = 0 */
    xor     %r9d, %r9d              /* i = 0 */
    test    %edx, %edx
    jg      .Lw_ts_ok
    mov     $4, %edx
.Lw_ts_ok:
    mov     %edx, %r10d             /* ts = tab_size */
.Lw_loop:
    cmp     %esi, %r9d
    jge     .Lw_done
    movslq  %r9d, %rcx
    movzbl  (%rdi, %rcx), %r11d     /* c = (unsigned char)s[i] */
    cmp     $0x80, %r11d
    jb      .Lw_c1
    mov     %r11d, %eax
    and     $0xE0, %eax
    cmp     $0xC0, %eax
    je      .Lw_c2
    mov     %r11d, %eax
    and     $0xF0, %eax
    cmp     $0xE0, %eax
    je      .Lw_c3
    mov     %r11d, %eax
    and     $0xF8, %eax
    cmp     $0xF0, %eax
    je      .Lw_c4
.Lw_c1:
    mov     $1, %ecx
    jmp     .Lw_clamp
.Lw_c2:
    mov     $2, %ecx
    jmp     .Lw_clamp
.Lw_c3:
    mov     $3, %ecx
    jmp     .Lw_clamp
.Lw_c4:
    mov     $4, %ecx
.Lw_clamp:
    mov     %r9d, %eax
    add     %ecx, %eax
    cmp     %esi, %eax
    jle     .Lw_check_tab
    mov     %esi, %ecx
    sub     %r9d, %ecx
.Lw_check_tab:
    cmp     $9, %r11d               /* c == '\t' ? */
    jne     .Lw_notab
    mov     %r8d, %eax
    cdq
    idiv    %r10d                   /* %edx = w % ts */
    mov     %r10d, %eax
    sub     %edx, %eax              /* ts - (w % ts) */
    add     %eax, %r8d
    jmp     .Lw_next
.Lw_notab:
    cmp     $4, %ecx
    sete    %al
    movzbl  %al, %eax
    inc     %eax                    /* (clen == 4) ? 2 : 1 */
    add     %eax, %r8d
.Lw_next:
    add     %ecx, %r9d
    jmp     .Lw_loop
.Lw_done:
    mov     %r8d, %eax
    ret
.size cti_asm_utf8_str_width, .-cti_asm_utf8_str_width

.section .note.GNU-stack,"",@progbits
