# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "json"

# Behind SIGFACTORY_CLOSED_HYPOTHESIS=1, a string of code that a def
# builds from its own parameters is read once for each call of the def
# that the texts make with literal arguments, so it defines those names
# only. Each type the run gives stands on that hypothesis and says so.
# Where a call, an alias, a method object, a super, or a send of a
# computed name may pass the def something else, or something may set the
# parameter before the string runs, the string still defines any name.
class ClosedHypothesisTest < Minitest::Test
  MACRO = <<~SOURCE
    class Base
      def self.markdown(name, strict: loading)
        class_eval <<-CODE, __FILE__, __LINE__ + 1
          def \#{name} = "\#{name}"
          def \#{name}? = true
        CODE
      end
    end
  SOURCE
  PAGE = "class Page < Base\n  def size = 3\n  def body = 1\n  markdown :body\nend\n"

  def places(*extra, closed: true)
    texts = { "base.rb" => MACRO, "page.rb" => PAGE }
    extra.each_with_index { |text, index| texts["extra#{index}.rb"] = text }
    Sigfactory::Redefined.places(texts, closed:).keys.select { _1.first == "page.rb" }.map(&:last).sort
  end

  def test_a_literal_call_defines_its_names_only
    assert_equal [2, 3], places(closed: false)
    assert_equal [3], places
  end

  def test_each_literal_call_counts
    assert_equal [2, 3], places("class Other < Base\n  markdown \"size\"\nend\n")
  end

  {
    "a computed argument" => "Page.markdown(pick)\n",
    "a splat" => "Page.markdown(*names)\n",
    "a send of a computed name with arguments" => "Page.public_send(name, :x)\n",
    "a literal send with a computed argument" => "Page.send(:markdown, pick)\n",
    "a method object" => "Page.method(:markdown)\n",
    "an alias" => "class << Base\n  alias_method :md, :markdown\nend\n",
    "a symbol block" => "[Page].each(&:markdown)\n",
    "a super" => "class Sub < Base\n  def self.markdown(name) = super\nend\n"
  }.each do |label, text|
    define_method("test_#{label.tr(" ", "_")}_keeps_any_name") do
      assert_equal [2, 3], places(text)
    end
  end

  def test_a_write_of_the_parameter_keeps_any_name
    texts = { "base.rb" => MACRO.sub("class_eval", "name = pick\n    class_eval"), "page.rb" => PAGE }
    assert_equal [["page.rb", 2], ["page.rb", 3]], Sigfactory::Redefined.places(texts, closed: true).keys.select { _1.first == "page.rb" }.sort
  end

  def test_code_that_runs_before_the_string_keeps_any_name
    texts = { "base.rb" => MACRO.sub("class_eval", "prepare(name).x\n    class_eval"), "page.rb" => PAGE }
    assert_equal [["page.rb", 2], ["page.rb", 3]], Sigfactory::Redefined.places(texts, closed: true).keys.select { _1.first == "page.rb" }.sort
  end

  def test_a_default_that_reads_the_parameter_keeps_any_name
    texts = { "base.rb" => MACRO.sub("strict: loading", "strict: loading(name)"), "page.rb" => PAGE }
    assert_equal [["page.rb", 2], ["page.rb", 3]], Sigfactory::Redefined.places(texts, closed: true).keys.select { _1.first == "page.rb" }.sort
  end

  def run_rbs(switch)
    Dir.mktmpdir do |root|
      Probe.write(root, "reader.gemspec", 'Gem::Specification.new { |s| s.name = "reader" }')
      Probe.write(root, "lib/base.rb", MACRO)
      Probe.write(root, "lib/page.rb", PAGE)
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      before = ENV.fetch("SIGFACTORY_CLOSED_HYPOTHESIS", nil)
      ENV["SIGFACTORY_CLOSED_HYPOTHESIS"] = switch
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      kept = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
      [Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sum("") { File.read(_1) }, kept.fetch("hypotheses", [])]
    ensure
      ENV["SIGFACTORY_CLOSED_HYPOTHESIS"] = before
    end
  end

  def test_the_types_say_they_stand_on_the_hypothesis
    written, hypotheses = run_rbs("0")
    assert_match(/def size: \(\) .*-> untyped$/, written)
    assert_empty hypotheses
    written, hypotheses = run_rbs("1")
    assert_match(/%a\{hypothesis: H_closed\} def size: \(\) .*-> ::Integer$/, written)
    assert_match(/def body: \(\) .*-> untyped$/, written)
    assert_equal ["H_closed"], hypotheses
  end
end
