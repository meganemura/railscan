require "fileutils"
out=ARGV.fetch(0)
raise if File.exist?(out)
FileUtils.mkdir_p(out+"/app")
FileUtils.mkdir_p(out+"/sig")
File.write(out+"/Steepfile",%Q{target :app do\n signature "sig"\n check "app"\nend\n})
File.write(out+"/sig/box.rbs",<<~RBS)
  class Box
    def pack: (untyped value) -> untyped
    def read: (Box box, Symbol n, *untyped xs) -> untyped
    def relay: (Box box, *untyped, **untyped) -> untyped
  end
RBS
File.write(out+"/app/box.rb",<<~RUBY)
  class Box
    def pack(value) = value
    def read(box, n, *xs)
      box.pack(1)
      box.method(n).call("extra")
      box.public_method(n).call("extra")
      box.send(*xs)
      box.send(n)
      box.public_send(n, "extra")
      Box.instance_method(n).bind_call(box, "extra")
    end
    def relay(box, ...)
      box.send(...)
    end
  end
RUBY
