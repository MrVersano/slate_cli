# Exercise the backlinks picker in a real terminal with isolated notes/settings.
require "pty"
require "io/console"
require "tmpdir"
require "timeout"

binary = File.expand_path(ARGV.fetch(0))
Dir.mktmpdir("slate-backlinks-") do |folder|
  File.write(File.join(folder, "Plan.md"), "# Plan\n")
  children = (1..25).map { |number| "    - Nested detail #{number}" }.join("\n")
  File.write(File.join(folder, "Meeting.md"), "- First [[Plan]]\n#{children}\n- Milestone [[Plan]]\n")
  environment = { "HOME" => folder, "CFFIXED_USER_HOME" => folder, "TERM" => "xterm-256color" }
  PTY.spawn(environment, binary, folder) do |reader, writer, pid|
    reader.winsize = [30, 100]
    reaped = false
    begin
      Timeout.timeout(20) do
        wait_for = lambda do |text|
          output = +"".b
          output << reader.readpartial(8192) until output.include?(text.b)
        end
        send_keys = lambda { |keys| writer.write(keys); writer.flush }
        wait_for.call("Open Markdown")
        send_keys.call("Plan\r")
        wait_for.call("↩ 1")
        send_keys.call("\x02")
        wait_for.call("Nested detail")
        send_keys.call("\e[6~\e[6~")
        wait_for.call("Nested detail 25")
        send_keys.call("\t")
        wait_for.call("Meeting.md:27")
        send_keys.call("\e[B\r")
        wait_for.call("Meeting")
        send_keys.call("\x11")
        begin
          loop { reader.readpartial(8192) }
        rescue EOFError, Errno::EIO
        end
        _, status = Process.wait2(pid)
        reaped = true
        abort "Editor failed: #{status}" unless status.success?
      end
    ensure
      unless reaped
        Process.kill("KILL", pid) rescue Errno::ESRCH
        Process.wait(pid) rescue Errno::ECHILD
      end
    end
  end
end
puts "Backlinks count/picker/block scrolling/expansion/navigation checks passed"
