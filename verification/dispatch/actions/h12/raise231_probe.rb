require "test_helper"
require "tmpdir"
Dir.mktmpdir do |root|
  Probe.write(root, "hidden.gemspec", 'Gem::Specification.new { |s| s.name = "hidden" }')
  Probe.write(root, "lib/hidden.rb", <<~SOURCE)
    class Hidden
      def before(x)
        raise "x" unless x
        12
      end
      def arm(x)
        x ? 3 : raise("bad")
      end
      def rescued(x)
        raise "x" unless x
        12
      rescue RuntimeError
        "bad"
      end
      def looped(x)
        x ? 4 : loop {break "bad"}
      end
      def unknown(x)
        x ? x.no_such_method : raise
      end
      def after
        12
      end
    end
  SOURCE
  status, _, err = Shop.sigfactory(root,"init")
  raise err unless status == 0
  File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
  status, _, err = Shop.sigfactory(root, "rbs")
  raise err unless status == 0
  puts File.read("#{root}/sig/sigfactory/hidden.rbs")
end
