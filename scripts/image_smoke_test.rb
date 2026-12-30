# Verify Kitty image rendering and cleanup through a real PTY, without opening a GUI.
require "base64"
require "fileutils"
require "pty"
require "io/console"
require "timeout"
require "tmpdir"

binary = File.expand_path(ARGV.fetch(0))
Dir.mktmpdir("slate-image-smoke-") do |directory|
  image = File.join(directory, "pixel.png")
  File.binwrite(image, Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aX1kAAAAASUVORK5CYII="))
  note = File.join(directory, "note.md")
  File.write(note, "![Pixel](pixel.png)\nAfter image\n")
  environment = { "HOME" => directory, "CFFIXED_USER_HOME" => directory,
                  "TERM" => "xterm-256color", "TERM_PROGRAM" => "ghostty" }
  PTY.spawn(environment, binary, note) do |reader, writer, pid|
    reaped = false
    begin
      writer.winsize = [24, 80]
      Timeout.timeout(20) do
        output = +""
        output << reader.readpartial(4096) until output.include?("a=T,f=100,t=d")
        abort "Image transfer did not suppress replies" unless output.include?("C=1,q=2")
        # Open the command palette, which must remove the preview.
        writer.write("\x10")
        writer.flush
        output << reader.readpartial(4096) until output.include?("a=d,d=I,i=7300000")
        writer.write("\e")
        writer.flush
        sleep 0.15
        writer.write("\x11")
        writer.flush
        begin
          loop { output << reader.readpartial(4096) }
        rescue EOFError, Errno::EIO
        end
        _, status = Process.wait2(pid)
        reaped = true
        abort "Editor failed: #{status}" unless status.success?
      end
    ensure
      unless reaped
        begin
          Process.kill("KILL", pid)
          Process.wait(pid)
        rescue Errno::ESRCH, Errno::ECHILD
        end
      end
    end
  end
  abort "Rendering modified the note" unless File.read(note) == "![Pixel](pixel.png)\nAfter image\n"
end
puts "Image transfer, panel cleanup, and quit checks passed"
