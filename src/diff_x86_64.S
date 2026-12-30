/*
 * Pure x86_64 Assembly (System V AMD64 ABI) fast memory & diff primitives
 * for cti: 64-bit word memeq/memzero/memcpy, common prefix/suffix, and
 * batch line hashing.
 */

.text

/* int cti_asm_common_prefix(const char *a, int alen, const char *b, int blen) */
.globl cti_asm_common_prefix
.type cti_asm_common_prefix, @function
cti_asm_common_prefix:
    mov     %esi, %r8d
    cmp     %ecx, %r8d
    cmovg   %ecx, %r8d              /* min_len */
    xor     %eax, %eax
.Lcp_l:
    cmp     %r8d, %eax
    jge     .Lcp_d
    movb    (%rdi, %rax), %r9b
    cmpb    (%rdx, %rax), %r9b
    jne     .Lcp_d
    inc     %eax
    jmp     .Lcp_l
.Lcp_d:
    ret
.size cti_asm_common_prefix, .-cti_asm_common_prefix

/* int cti_asm_common_suffix(const char *a, int alen, const char *b, int blen) */
.globl cti_asm_common_suffix
.type cti_asm_common_suffix, @function
cti_asm_common_suffix:
    mov     %esi, %r8d
    cmp     %ecx, %r8d
    cmovg   %ecx, %r8d              /* min_len */
    xor     %eax, %eax
    movslq  %esi, %rsi
    movslq  %ecx, %rcx
.Lcs_l:
    cmp     %r8d, %eax
    jge     .Lcs_d
    dec     %rsi
    dec     %rcx
    movb    (%rdi, %rsi), %r9b
    cmpb    (%rdx, %rcx), %r9b
    jne     .Lcs_d
    inc     %eax
    jmp     .Lcs_l
.Lcs_d:
    ret
.size cti_asm_common_suffix, .-cti_asm_common_suffix

/* int cti_asm_memeq_fast(const void *a, const void *b, size_t n)
 * 8-byte qword equality loop + byte tail. Returns 1 if equal, 0 otherwise.
 */
.globl cti_asm_memeq_fast
.type cti_asm_memeq_fast, @function
cti_asm_memeq_fast:
    xor     %rcx, %rcx
.Lme_q:
    lea     8(%rcx), %rax
    cmp     %rdx, %rax
    ja      .Lme_b
    mov     (%rdi, %rcx), %r8
    cmp     (%rsi, %rcx), %r8
    jne     .Lme_no
    add     $8, %rcx
    jmp     .Lme_q
.Lme_b:
    cmp     %rdx, %rcx
    jae     .Lme_yes
    movb    (%rdi, %rcx), %r8b
    cmpb    (%rsi, %rcx), %r8b
    jne     .Lme_no
    inc     %rcx
    jmp     .Lme_b
.Lme_yes:
    mov     $1, %eax
    ret
.Lme_no:
    xor     %eax, %eax
    ret
.size cti_asm_memeq_fast, .-cti_asm_memeq_fast

/* void cti_asm_memzero_fast(void *dst, size_t n)
 * 8-byte qword zeroing + byte tail.
 */
.globl cti_asm_memzero_fast
.type cti_asm_memzero_fast, @function
cti_asm_memzero_fast:
    xor     %eax, %eax
    mov     %rsi, %rcx
    shr     $3, %rcx
    rep stosq
    mov     %rsi, %rcx
    and     $7, %rcx
    rep stosb
    ret
.size cti_asm_memzero_fast, .-cti_asm_memzero_fast

/* void *cti_asm_memcpy_fast(void *dst, const void *src, size_t n)
 * 8-byte qword copy + byte tail. Returns dst.
 */
.globl cti_asm_memcpy_fast
.type cti_asm_memcpy_fast, @function
cti_asm_memcpy_fast:
    mov     %rdi, %rax
    mov     %rdx, %rcx
    shr     $3, %rcx
    rep movsq
    mov     %rdx, %rcx
    and     $7, %rcx
    rep movsb
    ret
.size cti_asm_memcpy_fast, .-cti_asm_memcpy_fast

/* int cti_asm_memchr_fast(const void *s, unsigned char c, size_t n)
 * Scans for byte c in s[0..n). Returns index or -1.
 */
.globl cti_asm_memchr_fast
.type cti_asm_memchr_fast, @function
cti_asm_memchr_fast:
    xor     %rcx, %rcx
.Lmc_l:
    cmp     %rdx, %rcx
    jae     .Lmc_none
    cmpb    %sil, (%rdi, %rcx)
    je      .Lmc_hit
    inc     %rcx
    jmp     .Lmc_l
.Lmc_hit:
    mov     %ecx, %eax
    ret
.Lmc_none:
    mov     $-1, %eax
    ret
.size cti_asm_memchr_fast, .-cti_asm_memchr_fast

/* void cti_asm_hash_lines(const char **lines, const int *lens, uint64_t *out, int count)
 * Batch FNV-1a 64-bit hashing of count lines into out[0..count).
 * %rdi=lines, %rsi=lens, %rdx=out, %ecx=count
 */
.globl cti_asm_hash_lines
.type cti_asm_hash_lines, @function
cti_asm_hash_lines:
    push    %rbx
    push    %r12
    push    %r13
    movabs  $0xcbf29ce484222325, %r8
    movabs  $0x100000001b3, %r9
    xor     %r10d, %r10d            /* i = 0 */
.Lhl_outer:
    cmp     %ecx, %r10d
    jge     .Lhl_done
    mov     (%rdi, %r10, 8), %r11   /* line ptr */
    movslq  (%rsi, %r10, 4), %rbx   /* line len */
    mov     %r8, %rax               /* hash = offset basis */
    xor     %r12, %r12              /* j = 0 */
.Lhl_in:
    cmp     %rbx, %r12
    jge     .Lhl_store
    movzbl  (%r11, %r12), %r13d
    xor     %r13, %rax
    imul    %r9, %rax
    inc     %r12
    jmp     .Lhl_in
.Lhl_store:
    mov     %rax, (%rdx, %r10, 8)
    inc     %r10d
    jmp     .Lhl_outer
.Lhl_done:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size cti_asm_hash_lines, .-cti_asm_hash_lines

.section .note.GNU-stack,"",@progbits
