# frozen_string_literal: true

# Holds the certificate of the `find` contract to what it is for: Lean
# accepts the overloads that the generator writes, and refuses a result
# that lost a shape, gained one, or changed, a form that is gone, and a
# model that the report names and the RBS gives no `find`. Each case runs
# the writer and Lean on a made-up output folder, so it needs `lean` and
# no application.

require "minitest/autorun"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "model_find"

class ModelFindCertificateTest < Minitest::Test
  ALIASES = <<~RBS
    module ::ActionController
      type scalar_parameter = ::String | ::Symbol | ::Numeric | bool
      type parameter_value = scalar_parameter | ::ActionController::Parameters | ::Array[::Object] | nil
    end
    class ::ActionController::Parameters
    end
  RBS

  def self.model
    @model ||= begin
      build = Dir.mktmpdir
      Minitest.after_run { FileUtils.remove_entry(build) }
      output, status = Open3.capture2e("lean", "-o", File.join(build, "ModelFind.olean"), File.join(__dir__, "ModelFind.lean"))
      raise "ModelFind.lean does not build:\n#{output}" unless status.success?
      build
    end
  end

  def written(parameters: true) = Contracts::ModelFind.overloads(parameters:)

  # Whether Lean accepts the certificate that the writer gives for a
  # report that names Parcel and an RBS file with these overloads of its
  # `find`, with what Lean printed. No overload leaves the class without one.
  def certified(overloads = written, models: ["Parcel"])
    Dir.mktmpdir do |output|
      File.write(File.join(output, "report.json"), JSON.generate({ models: }))
      find = overloads.empty? ? "" : "  def self.find: #{overloads.join("\n                | ")}\n"
      File.write(File.join(output, "signature.rbs"), "#{ALIASES}class ::Parcel\nend\nclass ::Parcel\n#{find}end\n")
      text, status = Open3.capture2e(RbConfig.ruby, File.join(__dir__, "model_find_certificate.rb"), output)
      raise "the writer failed:\n#{text}" unless status.success?
      printed, status = Open3.capture2e({ "LEAN_PATH" => self.class.model }, "lean", File.join(output, "Checks.lean"))
      [status.success?, printed]
    end
  end

  def changed(from, to, overloads = written)
    raise "#{from} is not one overload" unless overloads.count(from) == 1
    overloads.map { _1 == from ? to : _1 }
  end

  def test_the_overloads_that_the_generator_writes_are_accepted
    assert_equal [true, ""], certified
    assert_equal [true, ""], certified(written(parameters: false))
  end

  def test_several_values_that_give_only_a_list_are_refused
    id = Contracts::ModelFind::ID
    accepted, printed = certified(changed("(#{id}, #{id}, *(#{id})) -> (instance | ::Array[instance])", "(#{id}, #{id}, *(#{id})) -> ::Array[instance]"))
    refute accepted
    assert_includes printed, "is false"
  end

  def test_a_block_that_always_gives_a_record_is_refused
    refute certified(changed("() { (instance) -> boolish } -> instance?", "() { (instance) -> boolish } -> instance")).first
  end

  def test_one_value_that_may_give_nil_is_refused
    id = Contracts::ModelFind::ID
    refute certified(changed("(#{id}) -> instance", "(#{id}) -> instance?")).first
  end

  def test_a_result_that_names_the_class_is_refused
    id = Contracts::ModelFind::ID
    refute certified(changed("(#{id}) -> instance", "(#{id}) -> ::Parcel")).first
  end

  def test_a_raw_parameter_that_gives_only_the_record_is_refused
    raw = Contracts::ModelFind::RAW
    refute certified(changed("(#{raw}) -> (instance | ::Array[instance])", "(#{raw}) -> instance")).first
  end

  def test_a_value_of_another_type_is_refused
    id = Contracts::ModelFind::ID
    refute certified(changed("(#{id}) -> instance", "(::Object) -> instance")).first
  end

  def test_a_form_that_is_gone_is_refused
    list = "(::Array[#{Contracts::ModelFind::ID}]) -> ::Array[instance]"
    assert_includes written, list
    refute certified(written - [list]).first
  end

  def test_a_model_of_the_report_with_no_find_is_refused
    refute certified([]).first
  end

  def test_a_run_that_typed_no_model_has_nothing_to_decide
    assert_equal [true, ""], certified([], models: [])
  end
end
