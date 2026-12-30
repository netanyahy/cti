#!/usr/bin/env perl
use strict;
use warnings;
use File::Basename qw(dirname);
use Cwd qw(abs_path);

# cti_syntax_gen.pl — Keyword table auditor & C++ table generator for cti syntax highlighter

my $ROOT       = abs_path(dirname(__FILE__) . '/..');
my $SYNTAX_CPP = "$ROOT/src/syntax.cpp";

my %PRESETS = (
    go => {
        kw1 => [qw(
            break case chan const continue default defer else fallthrough
            for func go goto if import interface map package range return
            select struct switch type var
        )],
        kw2 => [qw(
            any bool byte comparable complex64 complex128 error float32 float64
            int int8 int16 int32 int64 rune string uint uint8 uint16 uint32
            uint64 uintptr true false iota nil append cap clear close copy
            delete len make max min new panic print println recover
        )],
    },
    rust => {
        kw1 => [qw(
            as async await break const continue crate dyn else enum extern
            false fn for if impl in let loop match mod move mut pub ref
            return self Self static struct super trait true type unsafe use
            where while
        )],
        kw2 => [qw(
            bool char str i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128
            usize f32 f64 Option Some None Result Ok Err Vec String Box Arc
            Rc Send Sync Copy Clone Drop Default
        )],
    },
    ruby => {
        kw1 => [qw(
            BEGIN END alias and begin break case class def defined? do else
            elsif end ensure false for if in module next nil not or redo
            rescue retry return self super then true undef unless until when
            while yield
        )],
        kw2 => [qw(
            Array BasicObject Dir ENV Encoding Enumerable Exception File
            Float Hash IO Integer Kernel Math Module NilClass Numeric Object
            Proc Range Regexp String Struct Symbol Thread Time puts print
            require require_relative attr_reader attr_writer attr_accessor
        )],
    },
    perl => {
        kw1 => [qw(
            and cmp continue CORE do else elsif eq exp for foreach ge gt if
            le lock lt m my ne no or our package q qq qr qw qx return s
            state sub tr unless until use while x xor y
        )],
        kw2 => [qw(
            abs chomp chop close defined die each eval exists grep join keys
            length local map open pop print printf push ref reverse say
            scalar shift sort split sprintf strict substr undef values warn
            warnings
        )],
    },
    asm => {
        kw1 => [qw(
            mov movzx movsx lea add sub imul idiv mul div inc dec neg and or
            xor not shl shr sal sar rol ror cmp test jmp je jne jz jnz jl
            jle jg jge ja jae jb jbe call ret push pop nop syscall cpuid
            cmove cmovne cmovl cmovg rep movsb stosb scasb cmpsb
        )],
        kw2 => [qw(
            rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15
            eax ebx ecx edx esi edi ebp esp al bl cl dl sil dil r8b r9b
            xmm0 xmm1 xmm2 xmm3 ymm0 ymm1 ymm2 ymm3
        )],
    },
);

sub emit_table {
    my ($name, $words) = @_;
    my %seen;
    my @sorted = sort grep { !$seen{$_}++ } @$words;
    print "static const char *${name}[] = {\n";
    my $line = "    ";
    for my $w (@sorted) {
        my $tok = qq{"$w", };
        if (length($line) + length($tok) > 78) {
            print "$line\n";
            $line = "    ";
        }
        $line .= $tok;
    }
    print "${line}NULL\n};\n\n";
}

sub audit_syntax_cpp {
    open my $fh, '<', $SYNTAX_CPP or die "Cannot open $SYNTAX_CPP: $!\n";
    local $/;
    my $src = <$fh>;
    close $fh;

    print "\e[1;36m==> cti Syntax Keyword Table Audit ($SYNTAX_CPP)\e[0m\n";
    printf "%-14s %6s %8s  %s\n", "Table", "Words", "NullEnd", "Status";
    print "-" x 48, "\n";

    my ($tables, $total_words, $issues) = (0, 0, 0);
    while ($src =~ /static\s+const\s+char\s*\*([A-Z0-9_]+_KW[12])\[\]\s*=\s*\{(.*?)\};/sg) {
        my ($name, $body) = ($1, $2);
        my @words = ($body =~ /"([^"]+)"/g);
        my $has_null = ($body =~ /\bNULL\b/) ? 1 : 0;

        my (%seen, @dups);
        for my $w (@words) {
            push @dups, $w if $seen{$w}++;
        }

        my $status = "OK";
        if (!$has_null) {
            $status = "MISSING NULL";
            $issues++;
        } elsif (@dups) {
            $status = "DUPLICATES: " . join(", ", @dups);
            $issues++;
        }

        printf "%-14s %6d %8s  %s\n", $name, scalar(@words), ($has_null ? "yes" : "NO"), $status;
        $tables++;
        $total_words += scalar(@words);
    }

    print "-" x 48, "\n";
    printf "TOTAL: %d tables, %d keywords, %d issues\n", $tables, $total_words, $issues;
    exit($issues ? 1 : 0);
}

my $cmd = $ARGV[0] // '--audit';
if ($cmd eq '--emit') {
    my $lang = lc($ARGV[1] // '');
    if (!exists $PRESETS{$lang}) {
        die "Usage: $0 --emit <" . join('|', sort keys %PRESETS) . ">\n";
    }
    my $prefix = uc($lang);
    emit_table("${prefix}_KW1", $PRESETS{$lang}{kw1});
    emit_table("${prefix}_KW2", $PRESETS{$lang}{kw2});
} elsif ($cmd eq '--list') {
    print join("\n", sort keys %PRESETS), "\n";
} else {
    audit_syntax_cpp();
}
