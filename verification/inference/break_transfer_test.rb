# frozen_string_literal: true
require_relative "break_transfer"
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  src = a.fetch("source")
  facts = BreakTransfer.solve(src)
  baseline = a.fetch("results")
  methods = baseline.fetch("methods")
  vars = baseline.fetch("variables")
  raise unless methods.size == 21 && vars.size == 1
  types = (methods+vars).to_h { |m| [m["name"].to_sym,m["type"]] }
  conflicts = types.select do |name,type|
    type && (a["observed"].fetch(name.to_s) - type.split(" | ")).any?
  end
  raise unless conflicts.keys.sort == (facts.keys - [:argument]).sort
  raise unless facts.values.all? { !_1[:verified] }
  facts.each do |name,fact|
    raise unless a["observed"].fetch(name.to_s).sort == fact[:types].sort
  end
  raise unless facts[:read][:path] == [:stored,:@saved,:read]
  raise unless facts[:member][:path] == [:bare,:member]
  raise unless facts[:tail][:binding][:index] == 1 && facts[:head][:binding][:index].zero?
  raise if BreakTransfer.solve(src.gsub("|item|","|(item,)|"))[:unpack]
  raise if BreakTransfer.solve(src.gsub("|item|","|item, other|"))[:tail]
  raise if BreakTransfer.solve(src.sub("def read = @saved","def other; @saved = true; end; def read = @saved"))[:read]
  raise if BreakTransfer.solve(src.sub("y = x","y = x; z = (y = 9)"))[:local]
  raise if BreakTransfer.solve(src.sub("def bare = [1]","def bare = []"))[:via_call]
  raise if BreakTransfer.solve(src.sub("def bare = [1].each { break }","def bare = via_call"))[:member]
  raise if BreakTransfer.solve(src.sub("break :seen","break unknown"))[:conditional]
  p [methods.size,vars.size,conflicts.keys]
  [types,facts]
end
raise unless runs.uniq.one?
src = <<~RB
  class Select
    def pick(x,y) = y
    def a = pick(1,[1].each { break })
    def b = pick(2,pick(1,[1].each { break :ok }))
  end
RB
facts = BreakTransfer.solve(src)
raise unless facts.keys.sort == [:a,:b] && facts[:a][:result] == "nil" && facts[:b][:result] == "::Symbol"
raise unless facts[:b][:contexts].map { _1[:index] } == [1,1]
["def pick(x,y) = x","def pick(x,y=1) = y","def pick(x,y) = y.to_s","def pick(y) = y"].each do |definition|
  raise unless BreakTransfer.solve(src.sub("def pick(x,y) = y",definition)).empty?
end
