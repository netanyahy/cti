#!/usr/bin/env ruby
# frozen_string_literal: true

# cti_stats.rb — Codebase & x86_64 Assembly breakdown analyzer for cti

ROOT = File.expand_path("..", __dir__)

GROUPS = {
  "C++"      => %w[.cpp .h],
  "Assembly" => %w[.S .s .asm],
  "Ruby"     => %w[.rb],
  "Perl"     => %w[.pl],
  "Go"       => %w[.go],
  "Awk"      => %w[.awk],
  "Build"    => %w[Makefile]
}.freeze

def classify(path)
  base = File.basename(path)
  ext  = File.extname(path)
  GROUPS.each do |lang, matchers|
    return lang if matchers.include?(ext) || matchers.include?(base)
  end
  nil
end

def collect_files(root)
  patterns = [
    File.join(root, "src", "*"),
    File.join(root, "scripts", "*"),
    File.join(root, "tools", "**", "*"),
    File.join(root, "Makefile")
  ]
  patterns.flat_map { |p| Dir.glob(p) }.select { |f| File.file?(f) }.sort
end

def extract_asm_symbols(path)
  syms = []
  File.foreach(path) do |line|
    if (m = line.match(/^\s*\.globl\s+([A-Za-z_][A-Za-z0-9_]*)/))
      syms << m[1]
    end
  end
  syms
end

def main
  totals = Hash.new { |h, k| h[k] = { files: 0, lines: 0, bytes: 0 } }
  asm_modules = []

  collect_files(ROOT).each do |file|
    lang = classify(file)
    next unless lang

    content = File.read(file, encoding: "UTF-8", invalid: :replace)
    lines = content.lines.count
    bytes = content.bytesize

    totals[lang][:files] += 1
    totals[lang][:lines] += lines
    totals[lang][:bytes] += bytes

    if lang == "Assembly"
      asm_modules << {
        name: File.basename(file),
        lines: lines,
        bytes: bytes,
        symbols: extract_asm_symbols(file)
      }
    end
  end

  grand_bytes = totals.values.sum { |v| v[:bytes] }
  grand_lines = totals.values.sum { |v| v[:lines] }

  puts "\e[1;36m==> cti Codebase & Assembly Breakdown\e[0m"
  puts format("%-12s %6s %8s %10s %8s", "Language", "Files", "Lines", "Bytes", "Share")
  puts "-" * 50

  totals.sort_by { |_, v| -v[:bytes] }.each do |lang, v|
    pct = grand_bytes.positive? ? (v[:bytes] * 100.0 / grand_bytes) : 0.0
    puts format("%-12s %6d %8d %10d %7.1f%%", lang, v[:files], v[:lines], v[:bytes], pct)
  end

  puts "-" * 50
  puts format("%-12s %6d %8d %10d %7.1f%%", "TOTAL", totals.values.sum { |v| v[:files] }, grand_lines, grand_bytes, 100.0)

  return if asm_modules.empty?

  total_syms = asm_modules.sum { |m| m[:symbols].size }
  puts "\n\e[1;35m==> x86_64 Assembly Modules (#{asm_modules.size} files, #{total_syms} exported symbols)\e[0m"
  asm_modules.each do |m|
    puts format("  %-20s %4d LOC  %6d B  (%d symbols)", m[:name], m[:lines], m[:bytes], m[:symbols].size)
  end
end

main if __FILE__ == $PROGRAM_NAME
