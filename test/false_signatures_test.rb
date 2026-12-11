# frozen_string_literal: true

require "test_helper"
require "railscan/false_signatures"

# What a method of the app's does not take of the calls a signature allows,
# read from the two shapes: the signature's parameters as RBS writes them,
# and the method's as Ruby reports them.
class FalseSignaturesTest < Minitest::Test
  AT = Railscan::FalseSignatures::Place.new(path: "sig/x.rbs", line: 1, column: 2)

  # The parameters Ruby reports for a method with this parameter list.
  def parameters(list)
    klass = Class.new { class_eval("def m(#{list}) = nil", __FILE__, __LINE__) }
    klass.instance_method(:m).parameters.map { |kind, name| Railscan::Facts::Parameter.new(kind: kind.to_s, name: name&.to_s) }
  end

  def shape(required: 0, optional: 0, rest: false, trailing: 0, required_keywords: [], optional_keywords: [], keyword_rest: false)
    Railscan::FalseSignatures::Shape.new(required: required, optional: optional, rest: rest, trailing: trailing,
                                         required_keywords: required_keywords, optional_keywords: optional_keywords,
                                         keyword_rest: keyword_rest, text: "()", at: AT)
  end

  def refusals(list, **shape) = Railscan::FalseSignatures.refusals(shape(**shape), parameters(list))

  def test_a_signature_that_allows_what_the_method_takes_is_refused_nothing
    assert_equal [], refusals("a, b = nil, *rest, c, size:, color: nil, **more, &block",
                              required: 1, optional: 1, rest: true, trailing: 1, required_keywords: ["size"], optional_keywords: ["color"], keyword_rest: true)
  end

  def test_fewer_positionals_than_the_method_needs
    assert_equal ["needs 2 positional arguments"], refusals("a, b", required: 1)
    assert_equal ["needs 1 positional argument"], refusals("a = nil, b", optional: 1)
  end

  def test_more_positionals_than_the_method_takes
    assert_equal ["takes at most 1 positional argument"], refusals("a", required: 1, optional: 1)
    assert_equal ["takes no positional arguments"], refusals("", required: 1)
  end

  def test_a_rest_where_the_method_has_none
    assert_equal ["takes at most 2 positional arguments"], refusals("a, b = nil", required: 1, rest: true)
    assert_equal [], refusals("a, *rest", required: 1, rest: true)
  end

  def test_a_keyword_the_method_does_not_take
    assert_equal ["takes no keyword color"], refusals("size:", required_keywords: ["size"], optional_keywords: ["color"])
    assert_equal [], refusals("size:, **more", required_keywords: ["size"], optional_keywords: ["color"])
  end

  def test_a_required_keyword_the_signature_does_not_require
    assert_equal ["requires the keyword size"], refusals("size:", optional_keywords: ["size"])
    assert_equal ["requires the keyword size"], refusals("size:, **more", keyword_rest: true)
  end

  def test_a_keyword_rest_where_the_method_has_none
    assert_equal ["takes no other keywords"], refusals("size: 1", keyword_rest: true)
    assert_equal ["takes no keywords"], refusals("**nil", optional_keywords: ["size"])
  end

  # Ruby hands keywords to a method that takes none as one more positional
  # argument: one more of those, not a keyword the method lacks.
  def test_keywords_to_a_method_that_takes_none_count_as_one_more_positional
    assert_equal [], refusals("a, options = {}", required: 1, optional_keywords: ["size"])
    assert_equal [], refusals("a, options", required: 1, required_keywords: ["size"])
    assert_equal ["needs 2 positional arguments"], refusals("a, options", required: 1, optional_keywords: ["size"])
    assert_equal ["takes at most 1 positional argument"], refusals("a", required: 1, keyword_rest: true)
  end

  # A C method of arity -1 and a method that forwards with `...` take
  # whatever they are given.
  def test_a_method_that_takes_anything_refuses_nothing
    everything = { required: 3, optional: 1, rest: true, required_keywords: ["size"], keyword_rest: true }
    assert_equal [], Railscan::FalseSignatures.refusals(shape(**everything), [Railscan::Facts::Parameter.new(kind: "rest", name: nil)])
    assert_equal [], refusals("...", **everything)
  end

  def test_each_refusal_is_said
    assert_equal ["needs 1 positional argument", "takes no keyword color", "takes no other keywords", "requires the keyword size"],
                 refusals("a, size:", optional_keywords: %w[size color], keyword_rest: true)
  end
end
