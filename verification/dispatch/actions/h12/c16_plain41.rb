require "test_helper"
require "tmpdir"
Dir.mktmpdir do |root|
  Probe.write(root, "hidden.gemspec", 'Gem::Specification.new { |s| s.name = "hidden" }')
  Probe.write(root, "lib/hidden.rb", <<~SOURCE)
    class Hidden
      def init
        x = while true; break "s"; end
        @a = x.itself
      end
      def read = @a
      def direct
        x = while true; break "s"; end
        x.itself
      end
      def param
        x = while true; break "s"; end
        accept(x)
      end
      def size = @size ||= 3
      private
      def accept(v) = v
    end
  SOURCE
  status, _, err = Shop.sigfactory(root,"init")
  raise err unless status == 0
  File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
  status, _, err = Shop.sigfactory(root, "rbs")
  raise err unless status == 0
  puts File.read("#{root}/sig/sigfactory/hidden.rbs")
end
