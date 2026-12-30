/*
 * Pure x86_64 AVX2 SIMD Assembly (System V AMD64 ABI) with runtime CPUID
 * detection and scalar fallback for cti.
 *
 * Exports:
 *   int    cti_asm_simd_has_avx2(void);
 *   size_t cti_asm_simd_count_lf(const char *buf, size_t len);
 *   size_t cti_asm_simd_find_byte(const char *buf, size_t len, unsigned char ch);
 *   int    cti_asm_simd_is_ascii(const char *buf, size_t len);
 */

.bss
.align 4
simd_avx2_cache:
    .long 0     /* 0 = uninitialized, 1 = unavailable, 2 = AVX2 ready */

.text

/* int cti_asm_simd_has_avx2(void) */
.globl cti_asm_simd_has_avx2
.type cti_asm_simd_has_avx2, @function
cti_asm_simd_has_avx2:
    mov     simd_avx2_cache(%rip), %eax
    test    %eax, %eax
    jz      .Lcpuid_probe
    dec     %eax
    ret
.Lcpuid_probe:
    push    %rbx
    /* Leaf 1: check OSXSAVE (bit 27) + AVX (bit 28) + POPCNT (bit 23) */
    mov     $1, %eax
    cpuid
    and     $0x18800000, %ecx
    cmp     $0x18800000, %ecx
    jne     .Lcpuid_no
    /* Check OS XCR0 saves XMM (bit 1) + YMM (bit 2) */
    xor     %ecx, %ecx
    xgetbv
    and     $6, %eax
    cmp     $6, %eax
    jne     .Lcpuid_no
    /* Leaf 7, subleaf 0: check AVX2 (EBX bit 5) */
    mov     $7, %eax
    xor     %ecx, %ecx
    cpuid
    test    $0x20, %ebx
    jz      .Lcpuid_no
    movl    $2, simd_avx2_cache(%rip)
    mov     $1, %eax
    pop     %rbx
    ret
.Lcpuid_no:
    movl    $1, simd_avx2_cache(%rip)
    xor     %eax, %eax
    pop     %rbx
    ret
.size cti_asm_simd_has_avx2, .-cti_asm_simd_has_avx2

/* size_t cti_asm_simd_count_lf(const char *buf, size_t len)
 * Counts '\n' bytes at 32 bytes/iteration using AVX2.
 * %rdi = buf, %rsi = len
 */
.globl cti_asm_simd_count_lf
.type cti_asm_simd_count_lf, @function
cti_asm_simd_count_lf:
    test    %rdi, %rdi
    jz      .Lclf_zero
    test    %rsi, %rsi
    jz      .Lclf_zero
    cmp     $32, %rsi
    jb      .Lclf_scalar_init

    mov     simd_avx2_cache(%rip), %eax
    cmp     $2, %eax
    je      .Lclf_avx2
    cmp     $1, %eax
    je      .Lclf_scalar_init
    /* Probe CPUID once */
    push    %rdi
    push    %rsi
    call    cti_asm_simd_has_avx2
    pop     %rsi
    pop     %rdi
    test    %eax, %eax
    jz      .Lclf_scalar_init

.Lclf_avx2:
    xor     %eax, %eax              /* total = 0 */
    mov     $0x0A, %edx
    vmovd   %edx, %xmm1
    vpbroadcastb %xmm1, %ymm1       /* ymm1 = 32 x '\n' */
.Lclf_avx2_loop:
    vmovdqu (%rdi), %ymm0
    vpcmpeqb %ymm1, %ymm0, %ymm0
    vpmovmskb %ymm0, %ecx
    popcnt  %ecx, %ecx
    add     %rcx, %rax
    add     $32, %rdi
    sub     $32, %rsi
    cmp     $32, %rsi
    jae     .Lclf_avx2_loop
    vzeroupper
    jmp     .Lclf_tail

.Lclf_scalar_init:
    xor     %eax, %eax
.Lclf_tail:
    test    %rsi, %rsi
    jz      .Lclf_done
.Lclf_scalar_loop:
    cmpb    $0x0A, (%rdi)
    jne     .Lclf_next
    inc     %rax
.Lclf_next:
    inc     %rdi
    dec     %rsi
    jnz     .Lclf_scalar_loop
.Lclf_done:
    ret
.Lclf_zero:
    xor     %eax, %eax
    ret
.size cti_asm_simd_count_lf, .-cti_asm_simd_count_lf

/* size_t cti_asm_simd_find_byte(const char *buf, size_t len, unsigned char ch)
 * Returns index of first matching byte, or len if not found.
 * %rdi = buf, %rsi = len, %edx = ch
 */
.globl cti_asm_simd_find_byte
.type cti_asm_simd_find_byte, @function
cti_asm_simd_find_byte:
    test    %rdi, %rdi
    jz      .Lfb_zero
    test    %rsi, %rsi
    jz      .Lfb_zero
    mov     %rdi, %r8               /* base = buf */
    mov     %rsi, %r9               /* orig_len = len */
    cmp     $32, %rsi
    jb      .Lfb_scalar

    mov     simd_avx2_cache(%rip), %eax
    cmp     $2, %eax
    je      .Lfb_avx2
    cmp     $1, %eax
    je      .Lfb_scalar
    push    %rdi
    push    %rsi
    push    %rdx
    call    cti_asm_simd_has_avx2
    pop     %rdx
    pop     %rsi
    pop     %rdi
    mov     %rdi, %r8
    mov     %rsi, %r9
    test    %eax, %eax
    jz      .Lfb_scalar

.Lfb_avx2:
    movzbl  %dl, %edx
    vmovd   %edx, %xmm1
    vpbroadcastb %xmm1, %ymm1
.Lfb_avx2_loop:
    vmovdqu (%rdi), %ymm0
    vpcmpeqb %ymm1, %ymm0, %ymm0
    vpmovmskb %ymm0, %ecx
    test    %ecx, %ecx
    jnz     .Lfb_avx2_hit
    add     $32, %rdi
    sub     $32, %rsi
    cmp     $32, %rsi
    jae     .Lfb_avx2_loop
    vzeroupper
    jmp     .Lfb_scalar

.Lfb_avx2_hit:
    bsf     %ecx, %ecx
    sub     %r8, %rdi
    lea     (%rdi, %rcx), %rax
    vzeroupper
    ret

.Lfb_scalar:
    test    %rsi, %rsi
    jz      .Lfb_not_found
.Lfb_scalar_loop:
    cmpb    %dl, (%rdi)
    je      .Lfb_scalar_hit
    inc     %rdi
    dec     %rsi
    jnz     .Lfb_scalar_loop
.Lfb_not_found:
    mov     %r9, %rax
    ret
.Lfb_scalar_hit:
    mov     %rdi, %rax
    sub     %r8, %rax
    ret
.Lfb_zero:
    xor     %eax, %eax
    ret
.size cti_asm_simd_find_byte, .-cti_asm_simd_find_byte

/* int cti_asm_simd_is_ascii(const char *buf, size_t len)
 * Returns 1 if all bytes in buf[0..len) have bit 7 clear (< 0x80), else 0.
 * %rdi = buf, %rsi = len
 */
.globl cti_asm_simd_is_ascii
.type cti_asm_simd_is_ascii, @function
cti_asm_simd_is_ascii:
    test    %rdi, %rdi
    jz      .Lia_yes
    test    %rsi, %rsi
    jz      .Lia_yes
    cmp     $32, %rsi
    jb      .Lia_scalar

    mov     simd_avx2_cache(%rip), %eax
    cmp     $2, %eax
    je      .Lia_avx2
    cmp     $1, %eax
    je      .Lia_scalar
    push    %rdi
    push    %rsi
    call    cti_asm_simd_has_avx2
    pop     %rsi
    pop     %rdi
    test    %eax, %eax
    jz      .Lia_scalar

.Lia_avx2:
.Lia_avx2_loop:
    vmovdqu (%rdi), %ymm0
    vpmovmskb %ymm0, %ecx
    test    %ecx, %ecx
    jnz     .Lia_avx2_no
    add     $32, %rdi
    sub     $32, %rsi
    cmp     $32, %rsi
    jae     .Lia_avx2_loop
    vzeroupper
    jmp     .Lia_scalar

.Lia_avx2_no:
    vzeroupper
    xor     %eax, %eax
    ret

.Lia_scalar:
    test    %rsi, %rsi
    jz      .Lia_yes
.Lia_scalar_loop:
    testb   $0x80, (%rdi)
    jnz     .Lia_no
    inc     %rdi
    dec     %rsi
    jnz     .Lia_scalar_loop
.Lia_yes:
    mov     $1, %eax
    ret
.Lia_no:
    xor     %eax, %eax
    ret
.size cti_asm_simd_is_ascii, .-cti_asm_simd_is_ascii

.section .note.GNU-stack,"",@progbits
