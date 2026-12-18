# frozen_string_literal: true

require "test_helper"
require "sigfactory/gem_calls"

# GemCalls writes the app's calls into the classes the lemmas declare, for
# the derivation of each gem to read back. A method stays incomplete while
# a call of its name is one the checker did not resolve.
class GemCallsTest < Minitest::Test
  P = Sigfactory::Parameters
  G = Sigfactory::GemCalls

  def call(name, reached, arguments = [["int", "::Integer"]], kind: "typed", line: 3, path: "app/models/crate.rb", keywords: {}, spread: nil)
    P::Call.new(path: path, line: line, name: name, kind: kind, receiver: "const", receiver_type: nil, reached: reached,
                arguments: arguments, keywords: keywords, spread: spread)
  end

  def test_the_calls_into_a_lemma_and_what_keeps_a_method_open
    owners = Set["::Lid", "::Lid::Seal"]
    calls = [
      call("press", ["::Lid#press"]),
      call("press", ["::Lid#press"], [["str", "::String"]], line: 4, keywords: { "hard" => "bool" }),
      call("stamp", ["::Lid::Seal.stamp"], [], spread: "*args", line: 5),
      call("stamp", [], [], kind: "untyped", line: 6),
      call("price", ["::Crate#price"], line: 7)
    ]
    names = [
      P::Name.new(path: "app/models/crate.rb", line: 8, owner: "::Crate", name: "press", how: "symbol", passes: nil),
      P::Name.new(path: "app/models/crate.rb", line: 9, owner: "::Crate", name: "price", how: "symbol", passes: nil),
      P::Name.new(path: "app/models/crate.rb", line: 10, owner: "::Crate", name: nil, how: "dynamic", passes: 1)
    ]
    document = G.document(calls, names, owners).fetch("app")
    rows = document.fetch("methods").to_h { [_1.fetch("target"), _1] }
    assert_equal ["::Lid#press", "::Lid::Seal.stamp"], rows.keys
    press = rows.fetch("::Lid#press")
    assert press.fetch("complete")
    assert_equal [["::Integer"], ["::String"]], press.fetch("calls").map { _1.fetch("arguments") }
    assert_equal({ "hard" => "bool" }, press.fetch("calls").last.fetch("keywords"))
    stamp = rows.fetch("::Lid::Seal.stamp")
    refute stamp.fetch("complete")
    assert_equal ["app/models/crate.rb:6 (untyped)"], stamp.fetch("open")
    assert_equal "*args", stamp.fetch("calls").first.fetch("spread")
    # The name of a method the app calls goes with it, and so does every
    # send by a name that is no literal; the name of the app's own does not.
    assert_equal [["press", "symbol"], [nil, "dynamic"]], document.fetch("names").map { [_1.fetch("name"), _1.fetch("how")] }
    assert_match(/\A\h{64}\z/, document.fetch("digest"))
    other = G.document(calls.take(1), names, owners).fetch("app").fetch("digest")
    refute_equal document.fetch("digest"), other, "another set of calls is another document"
  end
end
