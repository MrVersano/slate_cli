# Exercise the installed editor through a real terminal, with isolated settings.
require "fileutils"
require "open3"
require "pty"
require "timeout"
require "tmpdir"

binary = File.expand_path(ARGV.fetch(0))
expected_version = ARGV[1]
if expected_version
  output, status = Open3.capture2(binary, "--version")
  abort "Unexpected version: #{output.inspect}" unless status.success? && output.strip == "slate #{expected_version}"
end

Dir.mktmpdir("slate-smoke-") do |directory|
  note = File.join(directory, "note.md")
  File.write(note, "Original note\n")
  environment = { "HOME" => directory, "CFFIXED_USER_HOME" => directory, "TERM" => "xterm-256color" }
  PTY.spawn(environment, binary, note) do |reader, writer, pid|
    reaped = false
    begin
      Timeout.timeout(20) do
        output = +""
        output << reader.readpartial(4096) until output.include?("\e[?2004h")
        # Undo the last character, redo with Command+Shift+Z, then save and quit.
        writer.write("Homebrew test\x1a\e[122;10u\x11")
        writer.flush
        begin
          loop { reader.readpartial(4096) }
        rescue EOFError, Errno::EIO
          # A closed PTY reports EIO on macOS.
        end
        _, status = Process.wait2(pid)
        reaped = true
        abort "Editor failed: #{status}" unless status.success?
      end
    ensure
      unless reaped
        begin
          Process.kill("KILL", pid)
        rescue Errno::ESRCH
        end
        begin
          Process.wait(pid)
        rescue Errno::ECHILD
        end
      end
    end
  end
  abort "Editor did not save the inserted text" unless File.read(note) == "Homebrew testOriginal note\n"
end
puts "Version and edit/undo/redo/save/quit checks passed"
