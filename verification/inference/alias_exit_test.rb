# frozen_string_literal: true
require_relative "alias_exit"
src = "module A; module B; def f; render; end; alias_method :g, :f; end; end"
check = ->(s) { AliasExit.pair(s,"A::B","f") }
raise unless check.call(src) == ["f","g",1,1]
["other.alias_method :g, :f","alias_method :g, :h","alias_method :g, variable",
 "alias_method :g, :f; def f; nil; end", "alias_method :f, :f"].each do |invalid|
  raise invalid if check.call(src.sub("alias_method :g, :f",invalid))
end
raise if check.call(src.sub("def f","def self.f"))
