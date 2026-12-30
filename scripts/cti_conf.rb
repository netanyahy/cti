#!/usr/bin/env ruby
# frozen_string_literal: true

# cti_conf.rb — Configuration validator & theme switcher for cti.conf

require "optparse"

ROOT = File.expand_path("..", __dir__)
DEFAULT_CONF = File.join(ROOT, "cti.conf")
USER_CONF = File.expand_path("~/.config/cti/cti.conf")

VALID_THEMES = %w[charcoal obsidian transparent catppuccin tokyonight nord light].freeze
VALID_SIDES  = %w[left right].freeze
VALID_CURSOR = %w[true false blue white orange red green yellow purple cyan pink gray].freeze

BOOL_KEYS = %w[
  show_tabs statusline line_numbers relative_numbers nerd_icons
  expand_tab auto_indent auto_pairs highlight_current_word
  trailing_whitespace trim_on_save mouse russian_keymap
  ignore_case smart_case hl_search persistent_undo confirm_quit
  sidebar_open show_hidden auto_complete auto_lint lsp_enabled
  lsp_auto_hover git_branch discord_rpc
].freeze

INT_RANGES = {
  "colorcolumn"            => (0..240),
  "tab_size"               => (1..16),
  "scrolloff"              => (0..50),
  "undo_levels"            => (10..10_000),
  "sidebar_width"          => (12..80),
  "output_height"          => (3..40),
  "autocomplete_min_chars" => (1..10)
}.freeze

def parse_config(path)
  entries = []
  File.foreach(path).with_index(1) do |raw, lineno|
    line = raw.strip
    next if line.empty? || line.start_with?("#")

    if (m = line.match(/^([A-Za-z0-9_]+)\s*=\s*(.+)$/))
      entries << { line: lineno, key: m[1].strip, value: m[2].strip }
    else
      entries << { line: lineno, key: nil, value: line, error: "malformed syntax" }
    end
  end
  entries
end

def validate(path)
  errors = []
  entries = parse_config(path)

  entries.each do |e|
    if e[:error]
      errors << "line #{e[:line]}: #{e[:error]} (#{e[:value]})"
      next
    end

    k = e[:key]
    v = e[:value]

    if k == "theme"
      errors << "line #{e[:line]}: unknown theme '#{v}' (valid: #{VALID_THEMES.join(', ')})" unless VALID_THEMES.include?(v)
    elsif k == "sidebar_side"
      errors << "line #{e[:line]}: invalid sidebar_side '#{v}'" unless VALID_SIDES.include?(v)
    elsif k == "cursorline"
      unless VALID_CURSOR.include?(v) || v.match?(/^#[0-9A-Fa-f]{6}$/)
        errors << "line #{e[:line]}: invalid cursorline '#{v}'"
      end
    elsif BOOL_KEYS.include?(k)
      errors << "line #{e[:line]}: #{k} expects true/false, got '#{v}'" unless %w[true false].include?(v)
    elsif INT_RANGES.key?(k)
      if v.match?(/^\d+$/)
        n = v.to_i
        range = INT_RANGES[k]
        errors << "line #{e[:line]}: #{k}=#{n} out of range #{range}" unless range.cover?(n)
      else
        errors << "line #{e[:line]}: #{k} expects integer, got '#{v}'"
      end
    elsif !%w[plugin discord_client_id].include?(k)
      errors << "line #{e[:line]}: unrecognized option '#{k}'"
    end
  end

  [entries, errors]
end

def set_theme(path, theme)
  unless VALID_THEMES.include?(theme)
    warn "Error: unknown theme '#{theme}'. Available: #{VALID_THEMES.join(', ')}"
    exit 1
  end

  text = File.read(path)
  updated = if text.match?(/^theme\s*=/)
              text.sub(/^theme\s*=.*$/, "theme = #{theme}")
            else
              "theme = #{theme}\n#{text}"
            end
  File.write(path, updated)
  puts "Updated theme in #{path} -> #{theme}"
end

options = { path: File.exist?(USER_CONF) ? USER_CONF : DEFAULT_CONF }
OptionParser.new do |opts|
  opts.banner = "Usage: cti_conf.rb [options]"
  opts.on("-f", "--file PATH", "Path to cti.conf") { |p| options[:path] = p }
  opts.on("-t", "--theme NAME", "Switch theme (#{VALID_THEMES.join(', ')})") { |t| options[:theme] = t }
  opts.on("--list-themes", "List supported themes") { options[:list_themes] = true }
end.parse!

if options[:list_themes]
  puts VALID_THEMES.join("\n")
  exit 0
end

unless File.exist?(options[:path])
  warn "Config file not found: #{options[:path]}"
  exit 1
end

set_theme(options[:path], options[:theme]) if options[:theme]

entries, errors = validate(options[:path])
if errors.empty?
  puts "\e[1;32mOK\e[0m #{options[:path]} (#{entries.size} settings validated)"
else
  puts "\e[1;31mFAIL\e[0m #{options[:path]}:"
  errors.each { |err| puts "  - #{err}" }
  exit 1
end
