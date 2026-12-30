/*
 * Pure x86_64 Assembly (System V AMD64 ABI) terminal CSI sequence parser
 * and RFC 3629 UTF-8 validator for cti.
 */

.text

/* int cti_asm_parse_csi_params(const char *s, int len, int *params, int max_params, unsigned char *final_byte)
 * Parses ANSI CSI parameter string (after "\x1b[") like "1;5A" or "<0;42;17M".
 * Writes integer params into params[0..n), sets *final_byte to final char (0x40..0x7E).
 * Returns number of parsed params, or -1 if incomplete/invalid.
 * %rdi=s, %esi=len, %rdx=params, %ecx=max_params, %r8=final_byte
 */
.globl cti_asm_parse_csi_params
.type cti_asm_parse_csi_params, @function
cti_asm_parse_csi_params:
    push    %rbx
    push    %r12
    xor     %r9d, %r9d              /* i = 0 */
    xor     %r10d, %r10d            /* count = 0 */
    xor     %r11d, %r11d            /* cur_val = 0 */
    xor     %r12d, %r12d            /* have_digit = 0 */
    /* Skip optional private prefix ('<', '?', '>') */
    cmp     %esi, %r9d
    jge     .Lcsi_fail
    movzbl  (%rdi), %eax
    cmp     $'<', %eax
    je      .Lcsi_skip_pfx
    cmp     $'?', %eax
    je      .Lcsi_skip_pfx
    cmp     $'>', %eax
    jne     .Lcsi_loop
.Lcsi_skip_pfx:
    inc     %r9d
.Lcsi_loop:
    cmp     %esi, %r9d
    jge     .Lcsi_fail
    movzbl  (%rdi, %r9), %eax
    /* Final byte 0x40..0x7E? */
    lea     -0x40(%rax), %ebx
    cmp     $0x3F, %ebx
    jb      .Lcsi_final
    /* Semicolon separator? */
    cmp     $';', %eax
    je      .Lcsi_semi
    /* Digit '0'..'9'? */
    lea     -'0'(%rax), %ebx
    cmp     $10, %ebx
    jae     .Lcsi_fail
    imul    $10, %r11d, %r11d
    add     %ebx, %r11d
    mov     $1, %r12d
    inc     %r9d
    jmp     .Lcsi_loop
.Lcsi_semi:
    cmp     %ecx, %r10d
    jge     .Lcsi_semi_rst
    mov     %r11d, (%rdx, %r10, 4)
    inc     %r10d
.Lcsi_semi_rst:
    xor     %r11d, %r11d
    xor     %r12d, %r12d
    inc     %r9d
    jmp     .Lcsi_loop
.Lcsi_final:
    test    %r12d, %r12d
    jz      .Lcsi_store_fb
    cmp     %ecx, %r10d
    jge     .Lcsi_store_fb
    mov     %r11d, (%rdx, %r10, 4)
    inc     %r10d
.Lcsi_store_fb:
    test    %r8, %r8
    jz      .Lcsi_ok
    movb    %al, (%r8)
.Lcsi_ok:
    mov     %r10d, %eax
    pop     %r12
    pop     %rbx
    ret
.Lcsi_fail:
    mov     $-1, %eax
    pop     %r12
    pop     %rbx
    ret
.size cti_asm_parse_csi_params, .-cti_asm_parse_csi_params

/* int cti_asm_is_utf8_valid(const char *s, size_t len)
 * Strict RFC 3629 UTF-8 byte-sequence validator. Returns 1 if valid, 0 if invalid.
 * %rdi=s, %rsi=len
 */
.globl cti_asm_is_utf8_valid
.type cti_asm_is_utf8_valid, @function
cti_asm_is_utf8_valid:
    xor     %rcx, %rcx
.Luv_loop:
    cmp     %rsi, %rcx
    jae     .Luv_ok
    movzbl  (%rdi, %rcx), %eax
    cmp     $0x80, %eax
    jb      .Luv_1
    /* 2-byte: 0xC2..0xDF followed by 0x80..0xBF */
    cmp     $0xC2, %eax
    jb      .Luv_bad
    cmp     $0xDF, %eax
    jbe     .Luv_2
    /* 3-byte: 0xE0..0xEF */
    cmp     $0xEF, %eax
    jbe     .Luv_3
    /* 4-byte: 0xF0..0xF4 */
    cmp     $0xF4, %eax
    jbe     .Luv_4
    jmp     .Luv_bad
.Luv_1:
    inc     %rcx
    jmp     .Luv_loop
.Luv_2:
    lea     2(%rcx), %rdx
    cmp     %rsi, %rdx
    ja      .Luv_bad
    movzbl  1(%rdi, %rcx), %eax
    and     $0xC0, %eax
    cmp     $0x80, %eax
    jne     .Luv_bad
    add     $2, %rcx
    jmp     .Luv_loop
.Luv_3:
    lea     3(%rcx), %rdx
    cmp     %rsi, %rdx
    ja      .Luv_bad
    movzbl  1(%rdi, %rcx), %edx
    mov     %edx, %r8d
    and     $0xC0, %r8d
    cmp     $0x80, %r8d
    jne     .Luv_bad
    /* Reject overlong E0 80..9F and surrogates ED A0..BF */
    cmp     $0xE0, %eax
    jne     .Luv_3_ed
    cmp     $0xA0, %edx
    jb      .Luv_bad
    jmp     .Luv_3_b2
.Luv_3_ed:
    cmp     $0xED, %eax
    jne     .Luv_3_b2
    cmp     $0xA0, %edx
    jae     .Luv_bad
.Luv_3_b2:
    movzbl  2(%rdi, %rcx), %edx
    and     $0xC0, %edx
    cmp     $0x80, %edx
    jne     .Luv_bad
    add     $3, %rcx
    jmp     .Luv_loop
.Luv_4:
    lea     4(%rcx), %rdx
    cmp     %rsi, %rdx
    ja      .Luv_bad
    movzbl  1(%rdi, %rcx), %edx
    mov     %edx, %r8d
    and     $0xC0, %r8d
    cmp     $0x80, %r8d
    jne     .Luv_bad
    cmp     $0xF0, %eax
    jne     .Luv_4_f4
    cmp     $0x90, %edx
    jb      .Luv_bad
    jmp     .Luv_4_b2
.Luv_4_f4:
    cmp     $0xF4, %eax
    jne     .Luv_4_b2
    cmp     $0x90, %edx
    jae     .Luv_bad
.Luv_4_b2:
    movzbl  2(%rdi, %rcx), %edx
    and     $0xC0, %edx
    cmp     $0x80, %edx
    jne     .Luv_bad
    movzbl  3(%rdi, %rcx), %edx
    and     $0xC0, %edx
    cmp     $0x80, %edx
    jne     .Luv_bad
    add     $4, %rcx
    jmp     .Luv_loop
.Luv_ok:
    mov     $1, %eax
    ret
.Luv_bad:
    xor     %eax, %eax
    ret
.size cti_asm_is_utf8_valid, .-cti_asm_is_utf8_valid

/* int cti_asm_classify_byte(unsigned char c)
 * Returns: 0=control, 1=printable ASCII, 2=UTF-8 continuation, 3=UTF-8 lead
 */
.globl cti_asm_classify_byte
.type cti_asm_classify_byte, @function
cti_asm_classify_byte:
    movzbl  %dil, %ecx
    cmp     $0x20, %ecx
    jb      .Lcb_ctrl
    cmp     $0x7F, %ecx
    jb      .Lcb_print
    je      .Lcb_ctrl
    cmp     $0xC0, %ecx
    jb      .Lcb_cont
    mov     $3, %eax
    ret
.Lcb_cont:
    mov     $2, %eax
    ret
.Lcb_print:
    mov     $1, %eax
    ret
.Lcb_ctrl:
    xor     %eax, %eax
    ret
.size cti_asm_classify_byte, .-cti_asm_classify_byte

.section .note.GNU-stack,"",@progbits
