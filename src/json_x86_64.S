/*
 * Pure x86_64 Assembly (System V AMD64 ABI) JSON & LSP framing lexer
 * primitives for cti.
 */

.text

/* int cti_asm_json_find_quote_end(const char *s)
 * Given s pointing right AFTER opening '"', returns offset of closing '"'
 * (skipping backslash escapes), or -1 if NUL reached first.
 */
.globl cti_asm_json_find_quote_end
.type cti_asm_json_find_quote_end, @function
cti_asm_json_find_quote_end:
    xor     %eax, %eax
.Ljq_loop:
    movzbl  (%rdi, %rax), %ecx
    test    %ecx, %ecx
    jz      .Ljq_fail
    cmp     $'"', %ecx
    je      .Ljq_done
    cmp     $'\\', %ecx
    je      .Ljq_esc
    inc     %eax
    jmp     .Ljq_loop
.Ljq_esc:
    cmpb    $0, 1(%rdi, %rax)
    je      .Ljq_fail
    add     $2, %eax
    jmp     .Ljq_loop
.Ljq_fail:
    mov     $-1, %eax
.Ljq_done:
    ret
.size cti_asm_json_find_quote_end, .-cti_asm_json_find_quote_end

/* int cti_asm_json_hex4(const char *s)
 * Parses 4 hex digits at s[0..3] into 0..65535, or -1 on error.
 */
.globl cti_asm_json_hex4
.type cti_asm_json_hex4, @function
cti_asm_json_hex4:
    xor     %eax, %eax              /* acc = 0 */
    xor     %ecx, %ecx              /* i = 0 */
.Ljh_loop:
    cmp     $4, %ecx
    jge     .Ljh_done
    movzbl  (%rdi, %rcx), %edx
    lea     -'0'(%rdx), %r8d
    cmp     $10, %r8d
    jb      .Ljh_add
    or      $0x20, %edx
    lea     -'a'(%rdx), %r8d
    cmp     $6, %r8d
    jae     .Ljh_fail
    add     $10, %r8d
.Ljh_add:
    shl     $4, %eax
    or      %r8d, %eax
    inc     %ecx
    jmp     .Ljh_loop
.Ljh_fail:
    mov     $-1, %eax
.Ljh_done:
    ret
.size cti_asm_json_hex4, .-cti_asm_json_hex4

/* int cti_asm_json_scan_num(const char *s)
 * Scans a JSON number token (-123.45e+6) and returns its byte length.
 */
.globl cti_asm_json_scan_num
.type cti_asm_json_scan_num, @function
cti_asm_json_scan_num:
    xor     %eax, %eax
    cmpb    $'-', (%rdi)
    jne     .Ljn_int
    inc     %eax
.Ljn_int:
    movzbl  (%rdi, %rax), %ecx
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jae     .Ljn_frac
    inc     %eax
    jmp     .Ljn_int
.Ljn_frac:
    cmpb    $'.', (%rdi, %rax)
    jne     .Ljn_exp
    inc     %eax
.Ljn_frac_loop:
    movzbl  (%rdi, %rax), %ecx
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jae     .Ljn_exp
    inc     %eax
    jmp     .Ljn_frac_loop
.Ljn_exp:
    movzbl  (%rdi, %rax), %ecx
    or      $0x20, %ecx
    cmp     $'e', %ecx
    jne     .Ljn_done
    inc     %eax
    movzbl  (%rdi, %rax), %ecx
    cmp     $'+', %ecx
    je      .Ljn_exp_sign
    cmp     $'-', %ecx
    jne     .Ljn_exp_loop
.Ljn_exp_sign:
    inc     %eax
.Ljn_exp_loop:
    movzbl  (%rdi, %rax), %ecx
    lea     -'0'(%rcx), %edx
    cmp     $10, %edx
    jae     .Ljn_done
    inc     %eax
    jmp     .Ljn_exp_loop
.Ljn_done:
    ret
.size cti_asm_json_scan_num, .-cti_asm_json_scan_num

/* int cti_asm_lsp_find_header_end(const char *buf, int len)
 * Finds "\r\n\r\n" in buf[0..len). Returns index of first '\r' or -1.
 * %rdi=buf, %esi=len
 */
.globl cti_asm_lsp_find_header_end
.type cti_asm_lsp_find_header_end, @function
cti_asm_lsp_find_header_end:
    cmp     $4, %esi
    jl      .Llhe_fail
    sub     $3, %esi                /* limit = len - 3 */
    xor     %eax, %eax
    mov     $0x0a0d0a0d, %edx       /* "\r\n\r\n" little-endian */
.Llhe_loop:
    cmp     %esi, %eax
    jge     .Llhe_fail
    cmpl    %edx, (%rdi, %rax)
    je      .Llhe_done
    inc     %eax
    jmp     .Llhe_loop
.Llhe_fail:
    mov     $-1, %eax
.Llhe_done:
    ret
.size cti_asm_lsp_find_header_end, .-cti_asm_lsp_find_header_end

/* int cti_asm_parse_u32(const char *s, int len, unsigned int *out)
 * Parses unsigned decimal integer from s[0..len). Returns 1 on success, 0 on empty/non-digit.
 * %rdi=s, %esi=len, %rdx=out
 */
.globl cti_asm_parse_u32
.type cti_asm_parse_u32, @function
cti_asm_parse_u32:
    test    %esi, %esi
    jle     .Lpu_fail
    xor     %eax, %eax              /* val = 0 */
    xor     %ecx, %ecx              /* i = 0 */
.Lpu_loop:
    cmp     %esi, %ecx
    jge     .Lpu_ok
    movzbl  (%rdi, %rcx), %r8d
    sub     $'0', %r8d
    cmp     $10, %r8d
    jae     .Lpu_fail
    imul    $10, %eax, %eax
    add     %r8d, %eax
    inc     %ecx
    jmp     .Lpu_loop
.Lpu_ok:
    test    %rdx, %rdx
    jz      .Lpu_ret1
    mov     %eax, (%rdx)
.Lpu_ret1:
    mov     $1, %eax
    ret
.Lpu_fail:
    xor     %eax, %eax
    ret
.size cti_asm_parse_u32, .-cti_asm_parse_u32

/* int cti_asm_lsp_parse_content_len(const char *hdr, int len)
 * Scans LSP header block for "Content-Length:" (case-insensitive) and returns parsed int or -1.
 */
.section .rodata
.Lcl_key:
    .ascii "content-length:"
.text
.globl cti_asm_lsp_parse_content_len
.type cti_asm_lsp_parse_content_len, @function
cti_asm_lsp_parse_content_len:
    cmp     $16, %esi
    jl      .Llcl_fail
    push    %rbx
    lea     .Lcl_key(%rip), %r8
    mov     %esi, %r9d
    sub     $15, %r9d               /* max start offset */
    xor     %eax, %eax
.Llcl_scan:
    cmp     %r9d, %eax
    jg      .Llcl_fail_pop
    xor     %ecx, %ecx
.Llcl_cmp:
    cmp     $15, %ecx
    je      .Llcl_matched
    lea     (%rax, %rcx), %rdx
    movzbl  (%rdi, %rdx), %r10d
    lea     -'A'(%r10), %ebx
    cmp     $26, %ebx
    jae     .Llcl_lc
    or      $0x20, %r10d
.Llcl_lc:
    cmpb    (%r8, %rcx), %r10b
    jne     .Llcl_next
    inc     %ecx
    jmp     .Llcl_cmp
.Llcl_next:
    inc     %eax
    jmp     .Llcl_scan
.Llcl_matched:
    add     $15, %eax
.Llcl_ws:
    cmp     %esi, %eax
    jge     .Llcl_fail_pop
    movzbl  (%rdi, %rax), %ecx
    cmp     $' ', %ecx
    je      .Llcl_ws_adv
    cmp     $9, %ecx
    jne     .Llcl_digits
.Llcl_ws_adv:
    inc     %eax
    jmp     .Llcl_ws
.Llcl_digits:
    xor     %edx, %edx              /* val = 0 */
    xor     %r11d, %r11d            /* got_digit = 0 */
.Llcl_dloop:
    cmp     %esi, %eax
    jge     .Llcl_done
    movzbl  (%rdi, %rax), %ecx
    sub     $'0', %ecx
    cmp     $10, %ecx
    jae     .Llcl_done
    imul    $10, %edx, %edx
    add     %ecx, %edx
    mov     $1, %r11d
    inc     %eax
    jmp     .Llcl_dloop
.Llcl_done:
    pop     %rbx
    test    %r11d, %r11d
    jz      .Llcl_fail
    mov     %edx, %eax
    ret
.Llcl_fail_pop:
    pop     %rbx
.Llcl_fail:
    mov     $-1, %eax
    ret
.size cti_asm_lsp_parse_content_len, .-cti_asm_lsp_parse_content_len

.section .note.GNU-stack,"",@progbits
