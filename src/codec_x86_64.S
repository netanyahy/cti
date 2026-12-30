/*
 * Pure x86_64 Assembly (System V AMD64 ABI) codecs:
 * Base64 encode/decode (OSC52 clipboard), Hex encode/decode,
 * UTF-8 <-> UTF-32 codepoint decode/encode, and CRC32.
 */

.section .rodata
.Lb64_tbl:
    .ascii "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
.Lhex_tbl:
    .ascii "0123456789abcdef"

.text

/* size_t cti_asm_b64_encode(const unsigned char *src, size_t slen, char *dst)
 * Standard Base64 encoder. Writes NUL terminator. Returns encoded length.
 * %rdi=src, %rsi=slen, %rdx=dst
 */
.globl cti_asm_b64_encode
.type cti_asm_b64_encode, @function
cti_asm_b64_encode:
    push    %rbx
    lea     .Lb64_tbl(%rip), %r8
    mov     %rdx, %r9               /* out cursor */
    xor     %rcx, %rcx              /* i = 0 */
.Lb64_loop:
    lea     3(%rcx), %rax
    cmp     %rsi, %rax
    ja      .Lb64_tail
    movzbl  (%rdi, %rcx), %eax
    shl     $16, %eax
    movzbl  1(%rdi, %rcx), %r10d
    shl     $8, %r10d
    or      %r10d, %eax
    movzbl  2(%rdi, %rcx), %r10d
    or      %r10d, %eax             /* 24-bit triple in %eax */

    mov     %eax, %r10d
    shr     $18, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, (%r9)

    mov     %eax, %r10d
    shr     $12, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, 1(%r9)

    mov     %eax, %r10d
    shr     $6, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, 2(%r9)

    and     $63, %eax
    movb    (%r8, %rax), %bl
    movb    %bl, 3(%r9)

    add     $3, %rcx
    add     $4, %r9
    jmp     .Lb64_loop

.Lb64_tail:
    mov     %rsi, %r11
    sub     %rcx, %r11              /* rem = slen - i (0, 1, or 2) */
    test    %r11, %r11
    jz      .Lb64_done
    movzbl  (%rdi, %rcx), %eax
    shl     $16, %eax
    cmp     $2, %r11
    jne     .Lb64_rem1
    movzbl  1(%rdi, %rcx), %r10d
    shl     $8, %r10d
    or      %r10d, %eax
    mov     %eax, %r10d
    shr     $18, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, (%r9)
    mov     %eax, %r10d
    shr     $12, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, 1(%r9)
    mov     %eax, %r10d
    shr     $6, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, 2(%r9)
    movb    $'=', 3(%r9)
    add     $4, %r9
    jmp     .Lb64_done
.Lb64_rem1:
    mov     %eax, %r10d
    shr     $18, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, (%r9)
    mov     %eax, %r10d
    shr     $12, %r10d
    and     $63, %r10d
    movb    (%r8, %r10), %bl
    movb    %bl, 1(%r9)
    movb    $'=', 2(%r9)
    movb    $'=', 3(%r9)
    add     $4, %r9
.Lb64_done:
    movb    $0, (%r9)
    mov     %r9, %rax
    sub     %rdx, %rax
    pop     %rbx
    ret
.size cti_asm_b64_encode, .-cti_asm_b64_encode

/* size_t cti_asm_hex_encode(const unsigned char *src, size_t slen, char *dst)
 * Encodes slen bytes as 2*slen lowercase hex chars + NUL. Returns 2*slen.
 */
.globl cti_asm_hex_encode
.type cti_asm_hex_encode, @function
cti_asm_hex_encode:
    lea     .Lhex_tbl(%rip), %r8
    xor     %rcx, %rcx
    mov     %rdx, %r9
.Lhx_loop:
    cmp     %rsi, %rcx
    jae     .Lhx_done
    movzbl  (%rdi, %rcx), %eax
    mov     %eax, %r10d
    shr     $4, %r10d
    movb    (%r8, %r10), %r11b
    movb    %r11b, (%r9)
    and     $15, %eax
    movb    (%r8, %rax), %r11b
    movb    %r11b, 1(%r9)
    inc     %rcx
    add     $2, %r9
    jmp     .Lhx_loop
.Lhx_done:
    movb    $0, (%r9)
    mov     %r9, %rax
    sub     %rdx, %rax
    ret
.size cti_asm_hex_encode, .-cti_asm_hex_encode

/* int cti_asm_utf8_decode(const char *s, int len, uint32_t *cp_out)
 * Decodes one UTF-8 codepoint at s[0..len) into *cp_out. Returns bytes consumed (1..4) or 0.
 * %rdi=s, %esi=len, %rdx=cp_out
 */
.globl cti_asm_utf8_decode
.type cti_asm_utf8_decode, @function
cti_asm_utf8_decode:
    test    %esi, %esi
    jle     .Lud_zero
    movzbl  (%rdi), %eax
    cmp     $0x80, %eax
    jb      .Lud_1
    mov     %eax, %ecx
    and     $0xE0, %ecx
    cmp     $0xC0, %ecx
    je      .Lud_2
    mov     %eax, %ecx
    and     $0xF0, %ecx
    cmp     $0xE0, %ecx
    je      .Lud_3
    mov     %eax, %ecx
    and     $0xF8, %ecx
    cmp     $0xF0, %ecx
    je      .Lud_4
    /* Invalid lead byte -> replacement U+FFFD, advance 1 */
    mov     $0xFFFD, %eax
    jmp     .Lud_1
.Lud_1:
    test    %rdx, %rdx
    jz      .Lud_r1
    mov     %eax, (%rdx)
.Lud_r1:
    mov     $1, %eax
    ret
.Lud_2:
    cmp     $2, %esi
    jl      .Lud_inv
    and     $0x1F, %eax
    shl     $6, %eax
    movzbl  1(%rdi), %ecx
    and     $0x3F, %ecx
    or      %ecx, %eax
    test    %rdx, %rdx
    jz      .Lud_r2
    mov     %eax, (%rdx)
.Lud_r2:
    mov     $2, %eax
    ret
.Lud_3:
    cmp     $3, %esi
    jl      .Lud_inv
    and     $0x0F, %eax
    shl     $12, %eax
    movzbl  1(%rdi), %ecx
    and     $0x3F, %ecx
    shl     $6, %ecx
    or      %ecx, %eax
    movzbl  2(%rdi), %ecx
    and     $0x3F, %ecx
    or      %ecx, %eax
    test    %rdx, %rdx
    jz      .Lud_r3
    mov     %eax, (%rdx)
.Lud_r3:
    mov     $3, %eax
    ret
.Lud_4:
    cmp     $4, %esi
    jl      .Lud_inv
    and     $0x07, %eax
    shl     $18, %eax
    movzbl  1(%rdi), %ecx
    and     $0x3F, %ecx
    shl     $12, %ecx
    or      %ecx, %eax
    movzbl  2(%rdi), %ecx
    and     $0x3F, %ecx
    shl     $6, %ecx
    or      %ecx, %eax
    movzbl  3(%rdi), %ecx
    and     $0x3F, %ecx
    or      %ecx, %eax
    test    %rdx, %rdx
    jz      .Lud_r4
    mov     %eax, (%rdx)
.Lud_r4:
    mov     $4, %eax
    ret
.Lud_inv:
    mov     $0xFFFD, %eax
    jmp     .Lud_1
.Lud_zero:
    xor     %eax, %eax
    ret
.size cti_asm_utf8_decode, .-cti_asm_utf8_decode

/* int cti_asm_utf8_encode(uint32_t cp, char *dst)
 * Encodes Unicode codepoint cp into UTF-8 bytes at dst (up to 4 bytes). Returns byte count.
 * %edi=cp, %rsi=dst
 */
.globl cti_asm_utf8_encode
.type cti_asm_utf8_encode, @function
cti_asm_utf8_encode:
    cmp     $0x80, %edi
    jae     .Lue_gt1
    mov     %dil, (%rsi)
    mov     $1, %eax
    ret
.Lue_gt1:
    cmp     $0x800, %edi
    jae     .Lue_gt2
    mov     %edi, %eax
    shr     $6, %eax
    or      $0xC0, %eax
    mov     %al, (%rsi)
    mov     %edi, %eax
    and     $0x3F, %eax
    or      $0x80, %eax
    mov     %al, 1(%rsi)
    mov     $2, %eax
    ret
.Lue_gt2:
    cmp     $0x10000, %edi
    jae     .Lue_gt3
    mov     %edi, %eax
    shr     $12, %eax
    or      $0xE0, %eax
    mov     %al, (%rsi)
    mov     %edi, %eax
    shr     $6, %eax
    and     $0x3F, %eax
    or      $0x80, %eax
    mov     %al, 1(%rsi)
    mov     %edi, %eax
    and     $0x3F, %eax
    or      $0x80, %eax
    mov     %al, 2(%rsi)
    mov     $3, %eax
    ret
.Lue_gt3:
    mov     %edi, %eax
    shr     $18, %eax
    and     $0x07, %eax
    or      $0xF0, %eax
    mov     %al, (%rsi)
    mov     %edi, %eax
    shr     $12, %eax
    and     $0x3F, %eax
    or      $0x80, %eax
    mov     %al, 1(%rsi)
    mov     %edi, %eax
    shr     $6, %eax
    and     $0x3F, %eax
    or      $0x80, %eax
    mov     %al, 2(%rsi)
    mov     %edi, %eax
    and     $0x3F, %eax
    or      $0x80, %eax
    mov     %al, 3(%rsi)
    mov     $4, %eax
    ret
.size cti_asm_utf8_encode, .-cti_asm_utf8_encode

/* uint32_t cti_asm_crc32(const unsigned char *data, size_t len)
 * Standard IEEE 802.3 CRC-32 (polynomial 0xEDB88320).
 */
.globl cti_asm_crc32
.type cti_asm_crc32, @function
cti_asm_crc32:
    mov     $0xFFFFFFFF, %eax
    mov     $0xEDB88320, %r9d
    xor     %rcx, %rcx
.Lcrc_byte:
    cmp     %rsi, %rcx
    jae     .Lcrc_done
    movzbl  (%rdi, %rcx), %edx
    xor     %edx, %eax
    mov     $8, %r8d
.Lcrc_bit:
    mov     %eax, %edx
    and     $1, %edx
    neg     %edx                    /* 0 or 0xFFFFFFFF */
    and     %r9d, %edx
    shr     $1, %eax
    xor     %edx, %eax
    dec     %r8d
    jnz     .Lcrc_bit
    inc     %rcx
    jmp     .Lcrc_byte
.Lcrc_done:
    not     %eax
    ret
.size cti_asm_crc32, .-cti_asm_crc32

.section .note.GNU-stack,"",@progbits
