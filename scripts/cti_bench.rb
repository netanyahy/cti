#!/usr/bin/env ruby
# frozen_string_literal: true

# cti_bench.rb — Binary inspection, ASM symbol check & startup benchmark for cti

require "open3"

ROOT = File.expand_path("..", __dir__)
BIN  = File.join(ROOT, "cti")
RUNS = (ENV["CTI_BENCH_RUNS"] || 25).to_i

unless File.executable?(BIN)
  warn "Binary not found at #{BIN}. Run `make` first."
  exit 1
end

size_bytes = File.size(BIN)
puts "\e[1;36m==> cti Binary & Assembly Benchmark\e[0m"
puts format("  Binary: %s (%.2f KiB / %d bytes)", BIN, size_bytes / 1024.0, size_bytes)

# Verify exported x86_64 ASM symbols are linked into the binary
asm_syms = Dir.glob(File.join(ROOT, "src", "*_x86_64.S")).flat_map do |f|
  File.readlines(f).filter_map do |l|
    m = l.match(/^\s*\.globl\s+([A-Za-z_][A-Za-z0-9_]*)/)
    m && m[1]
  end
end.uniq

nm_out, status = Open3.capture2("nm", "-g", "--defined-only", BIN)
if status.success?
  linked = nm_out.lines.map { |l| l.split.last }.compact
  present = asm_syms & linked
  puts format("  ASM symbols linked: %d / %d", present.size, asm_syms.size)
else
  puts "  ASM symbols check: skipped (nm unavailable or stripped binary)"
end

# Benchmark cold startup latency (`cti --version`)
times_ms = []
RUNS.times do
  t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  _, st = Open3.capture2e(BIN, "--version")
  t1 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  next unless st.success?

  times_ms << (t1 - t0) * 1000.0
end

if times_ms.any?
  avg = times_ms.sum / times_ms.size
  puts format("  Startup (`--version`, %d runs): min=%.2f ms  avg=%.2f ms  max=%.2f ms",
              times_ms.size, times_ms.min, avg, times_ms.max)
else
  puts "  Startup benchmark: skipped"
end
