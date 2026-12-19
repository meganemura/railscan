# frozen_string_literal: true
require_relative "request_compare"
actual = [[JSON.generate([["::A","instance","item"]]),"::Item?"],["gap",nil]]
Dir.mktmpdir do |dir|
  check = lambda do |body,status,change=false|
    File.write("#{dir}/a.rbs","class ::A\n#{body}\nend\n")
    report = RequestCompare.compare(actual,dir)
    raise report.inspect unless report[:counts] == {status=>1} &&
      report[:rows].first[:visibility_change] == change && report[:total] == 2
  end
  sig = "private def item: () -> ::Item?"
  check.call(sig,:same_result)
  check.call(sig.delete_suffix("?"),:different_spelling_or_type)
  check.call(sig.sub("::Item?", "void"),:void)
  check.call("private\ndef item: () ?{ (?) -> untyped } -> untyped",:untyped_result)
  check.call("private def item: () { () -> void } -> untyped",:shape)
  check.call("private def item: (String) -> untyped",:shape)
  check.call("def item: () -> ::Item?",:same_result,true)
  check.call("alias item other",:unsupported,true)
  check.call("def self.item: () -> untyped",:missing_explicit)
  check.call("#{sig}\n#{sig}",:ambiguous)
  check.call("#{sig} | () -> untyped",:overload)
end
