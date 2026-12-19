# frozen_string_literal: true

require "test_helper"

class PlainAnnotationTest < Minitest::Test
  def test_unverified_result_hints
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "probe.gemspec"), "Gem::Specification.new { |s| s.name = 'probe' }")
      path = File.join(root, "lib/probe.rb")
      text = <<~'APP'
        class Probe
          def hinted(x)
            x #: String
          end

          def local(y)
            # @rbs y: Integer
            y
          end

          def literal
            "ok"
          end

          def marker
            "#: Integer"
          end
        end
      APP
      File.write(path, text)
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      rows = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      types = rows.to_h { |r| [r.fetch("name"), r["type"]] }
      assert_equal text, File.read(path)
      project = Sigfactory::Project.open(root)
      original = project.source("lib/probe.rb")
      project.plain_inference(true)
      masked = project.source("lib/probe.rb")
      assert_equal original.bytesize, masked.bytesize
      refute_includes masked, "x #: String"
      refute_includes masked, "@rbs y:"
      assert_includes masked, %q{"#: Integer"}
      project.plain_inference(false)
      assert_equal original, project.source("lib/probe.rb")
      assert_equal({ "hinted" => nil, "local" => nil, "literal" => "::String", "marker" => "::String" }, types)
    end
  end
end
