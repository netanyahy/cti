# Run with ruby tests/icons.rb [path to cti]
require "pty"
require "io/console"
require "tmpdir"
require "fileutils"
require "timeout"

bin = File.expand_path(ARGV[0] || File.join(__dir__, "../cti"))
Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    FileUtils.mkdir_p("config/cti")
    File.write("config/cti/cti.conf", "nerd_icons = true\nmouse = true\nlsp_enabled = false\ndiscord_rpc = false\ngit_branch = false\n")
    files = %w[тест.cpp b.c c.hpp file.xyz Makefile]
    files.each { |f| File.write(f, "int x;\n") }
    env = {"HOME"=>dir, "XDG_CONFIG_HOME"=>"#{dir}/config", "TERM"=>"xterm-256color"}
    master, slave = PTY.open
    slave.winsize = [24,120]
    pid = spawn(env, bin, "--tree", *files.first(2), in: slave, out: slave, err: slave)
    slave.close
    begin
      read_frame = lambda do
        data = +"".b
        Timeout.timeout(3) do
          data << master.readpartial(65536)
          data << master.readpartial(65536) while IO.select([master],nil,nil,0.12)
        end
        data.force_encoding("UTF-8").split("\e[H").last.gsub(/\e\[[0-9;?]*[a-zA-Z]/, "")
      end
      frame = read_frame.call
      [" тест.cpp", " b.c", " c.hpp", " file.xyz", " Makefile"].each do |label|
        raise "missing #{label}" unless frame.include?(label)
      end
      # The last column of tab 1 and the first column of tab 2.
      [[14,"C++"],[15,"c"]].each do |col,lang|
        master.write("\e[<0;#{col};1M\e[<0;#{col};1m")
        buf = read_frame.call
        raise "wrong tab at #{col}: #{buf[-210..]}" unless buf.include?(" #{lang} |")
      end
      master.write(":set noicons\r")
      plain = read_frame.call
      raise "icons still enabled" if plain.include?("")
      master.write(":set icons\r")
      raise "icons missing" unless read_frame.call.include?("")
      puts "OK: tree, tabs, status, UTF-8 clicks, icon toggle"
    ensure
      Process.kill("TERM",pid) rescue nil
      Process.wait(pid)
      master.close
    end
  end
end
