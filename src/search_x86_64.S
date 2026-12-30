/*
 * Pure x86_64 Assembly (System V AMD64 ABI) fuzzy matching, reverse search,
 * and document statistics primitives for cti.
 */

.text

/* int cti_asm_fuzzy_score(const char *text, const char *pat)
 * Case-insensitive fuzzy matcher with consecutive (+8) and word-boundary (+10)
 * bonuses. Returns score > 0 if all pattern chars match in order, else 0.
 * %rdi=text, %rsi=pat
 */
.globl cti_asm_fuzzy_score
.type cti_asm_fuzzy_score, @function
cti_asm_fuzzy_score:
    test    %rdi, %rdi
    jz      .Lfz_zero
    test    %rsi, %rsi
    jz      .Lfz_zero
    cmpb    $0, (%rsi)
    je      .Lfz_empty_pat
    push    %rbx
    xor     %eax, %eax              /* score = 0 */
    xor     %r8d, %r8d              /* ti = 0 */
    xor     %r9d, %r9d              /* pi = 0 */
    mov     $-2, %r10d              /* last_match = -2 */
.Lfz_loop:
    movzbl  (%rsi, %r9), %ecx       /* pc = pat[pi] */
    test    %ecx, %ecx
    jz      .Lfz_done
    /* fold pc to lowercase */
    lea     -'A'(%rcx), %edx
    cmp     $26, %edx
    jae     .Lfz_pc_ok
    or      $0x20, %ecx
.Lfz_pc_ok:
.Lfz_scan_t:
    movzbl  (%rdi, %r8), %edx       /* tc = text[ti] */
    test    %edx, %edx
    jz      .Lfz_fail
    lea     -'A'(%rdx), %r11d
    cmp     $26, %r11d
    jae     .Lfz_tc_ok
    or      $0x20, %edx
.Lfz_tc_ok:
    cmp     %ecx, %edx
    je      .Lfz_hit
    inc     %r8d
    jmp     .Lfz_scan_t
.Lfz_hit:
    add     $5, %eax                /* base match points */
    /* Consecutive match bonus */
    lea     1(%r10), %ebx
    cmp     %r8d, %ebx
    jne     .Lfz_boundary
    add     $8, %eax
.Lfz_boundary:
    test    %r8d, %r8d
    jz      .Lfz_bbonus
    movzbl  -1(%rdi, %r8), %ebx
    cmp     $'_' , %ebx
    je      .Lfz_bbonus
    cmp     $'/', %ebx
    je      .Lfz_bbonus
    cmp     $'.', %ebx
    je      .Lfz_bbonus
    cmp     $'-', %ebx
    je      .Lfz_bbonus
    cmp     $' ', %ebx
    jne     .Lfz_next
.Lfz_bbonus:
    add     $10, %eax
.Lfz_next:
    mov     %r8d, %r10d             /* last_match = ti */
    inc     %r8d
    inc     %r9d
    jmp     .Lfz_loop
.Lfz_fail:
    xor     %eax, %eax
.Lfz_done:
    pop     %rbx
    ret
.Lfz_empty_pat:
    mov     $1, %eax
    ret
.Lfz_zero:
    xor     %eax, %eax
    ret
.size cti_asm_fuzzy_score, .-cti_asm_fuzzy_score

/* int cti_asm_rfind_substr(const char *hay, int hlen, const char *needle, int nlen)
 * Reverse substring search. Returns highest byte offset or -1.
 * %rdi=hay, %esi=hlen, %rdx=needle, %ecx=nlen
 */
.globl cti_asm_rfind_substr
.type cti_asm_rfind_substr, @function
cti_asm_rfind_substr:
    test    %ecx, %ecx
    jle     .Lrf_end
    cmp     %esi, %ecx
    jg      .Lrf_none
    mov     %esi, %eax
    sub     %ecx, %eax              /* pos = hlen - nlen */
    movzbl  (%rdx), %r8d            /* needle[0] */
.Lrf_outer:
    test    %eax, %eax
    js      .Lrf_none
    movzbl  (%rdi, %rax), %r9d
    cmp     %r8d, %r9d
    jne     .Lrf_prev
    mov     $1, %r10d
.Lrf_inner:
    cmp     %ecx, %r10d
    jge     .Lrf_found
    lea     (%rax, %r10), %r11
    movzbl  (%rdi, %r11), %r9d
    cmpb    (%rdx, %r10), %r9b
    jne     .Lrf_prev
    inc     %r10d
    jmp     .Lrf_inner
.Lrf_prev:
    dec     %eax
    jmp     .Lrf_outer
.Lrf_end:
    mov     %esi, %eax
.Lrf_found:
    ret
.Lrf_none:
    mov     $-1, %eax
    ret
.size cti_asm_rfind_substr, .-cti_asm_rfind_substr

/* int cti_asm_count_words(const char *s, int len)
 * Counts whitespace-delimited words in s[0..len).
 */
.globl cti_asm_count_words
.type cti_asm_count_words, @function
cti_asm_count_words:
    xor     %eax, %eax              /* words = 0 */
    xor     %ecx, %ecx              /* i = 0 */
    xor     %edx, %edx              /* in_word = 0 */
.Lcw_loop:
    cmp     %esi, %ecx
    jge     .Lcw_done
    movzbl  (%rdi, %rcx), %r8d
    cmp     $' ', %r8d
    je      .Lcw_ws
    sub     $9, %r8d
    cmp     $5, %r8d
    jb      .Lcw_ws
    test    %edx, %edx
    jnz     .Lcw_adv
    inc     %eax
    mov     $1, %edx
    jmp     .Lcw_adv
.Lcw_ws:
    xor     %edx, %edx
.Lcw_adv:
    inc     %ecx
    jmp     .Lcw_loop
.Lcw_done:
    ret
.size cti_asm_count_words, .-cti_asm_count_words

/* int cti_asm_count_tabs(const char *s, int len)
 * Counts '\t' bytes in s[0..len).
 */
.globl cti_asm_count_tabs
.type cti_asm_count_tabs, @function
cti_asm_count_tabs:
    xor     %eax, %eax
    xor     %ecx, %ecx
.Lct_loop:
    cmp     %esi, %ecx
    jge     .Lct_done
    cmpb    $9, (%rdi, %rcx)
    sete    %dl
    movzbl  %dl, %edx
    add     %edx, %eax
    inc     %ecx
    jmp     .Lct_loop
.Lct_done:
    ret
.size cti_asm_count_tabs, .-cti_asm_count_tabs

/* int cti_asm_is_blank_line(const char *s, int len)
 * Returns 1 if s[0..len) contains only spaces/tabs/CR/LF, else 0.
 */
.globl cti_asm_is_blank_line
.type cti_asm_is_blank_line, @function
cti_asm_is_blank_line:
    xor     %ecx, %ecx
.Lbl_loop:
    cmp     %esi, %ecx
    jge     .Lbl_yes
    movzbl  (%rdi, %rcx), %eax
    cmp     $' ', %eax
    je      .Lbl_adv
    sub     $9, %eax
    cmp     $5, %eax
    jae     .Lbl_no
.Lbl_adv:
    inc     %ecx
    jmp     .Lbl_loop
.Lbl_yes:
    mov     $1, %eax
    ret
.Lbl_no:
    xor     %eax, %eax
    ret
.size cti_asm_is_blank_line, .-cti_asm_is_blank_line

.section .note.GNU-stack,"",@progbits
