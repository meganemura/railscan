require "test_helper"
require "tmpdir"
Dir.mktmpdir do |root|
  Probe.write(root, "hidden.gemspec", 'Gem::Specification.new { |s| s.name = "hidden" }')
  Probe.write(root, "lib/hidden.rb", <<~SOURCE)
    class Hidden
      def guard
        return false unless valid?
        true
      rescue ArgumentError
        raise unless valid?
        false
      end
      def alternate
        return 1 unless valid?
        true
      rescue ArgumentError
        raise unless valid?
        false
      end
      def valid? = true
    end
  SOURCE
  status, _, err = Shop.sigfactory(root,"init")
  raise err unless status == 0
  File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
  status, _, err = Shop.sigfactory(root, "rbs")
  raise err unless status == 0
  puts File.read("#{root}/sig/sigfactory/hidden.rbs")
end
