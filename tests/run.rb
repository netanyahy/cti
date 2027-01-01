# ruby tests/run.rb [cti]
require "pty"
require "io/console"
require "tmpdir"
require "timeout"

bin = File.expand_path(ARGV[0] || File.join(__dir__, "../cti"))
source = <<~CPP
  #include <iostream>
  int main() {
      int potatoes;
      std::cout << "potatoes? ";
      if (!(std::cin >> potatoes)) return 7;
      std::cout << "result=" << potatoes + 2;
  }
CPP
Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    File.write("p1.cpp", source)
    Dir.mkdir("cti")
    File.write("cti/cti.conf", "lsp_enabled = false\ndiscord_rpc = false\ngit_branch = false\n")
    master, slave = PTY.open
    slave.winsize = [24,100]
    pid = spawn({"HOME"=>dir,"XDG_CONFIG_HOME"=>dir,"TERM"=>"xterm-256color"},
                bin, "p1.cpp", in: slave, out: slave, err: slave)
    slave.close
    begin
      expect = lambda do |needle|
        data = +"".b
        Timeout.timeout(10) do
          data << master.readpartial(65536) until data.include?(needle.b)
        end
        data
      end
      expect.call("NORMAL")
      run = lambda do
        master.write(":run\r")
        expect.call("potatoes? ")
        sleep 0.6
      end
      run.call
      master.write("10\r")
      result = expect.call("Finished running p1.cpp (exit 0)")
      raise "wrong result" unless result.include?("result=12".b)
      run.call
      master.write("\x03")
      expect.call("Finished running p1.cpp (exit 130)")
      puts "OK: delayed input, output, second run, Ctrl+C"
    ensure
      Process.kill("TERM",pid) rescue nil
      Process.wait(pid)
      master.close
    end
  end
end
