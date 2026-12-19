# frozen_string_literal: true
require_relative "prior_inputs"
require_relative "poll_graph"

def num(x)
  case x
  when :a, false then 0
  when :b, true then 1
  else Integer(x)
  end
end

counts = Hash.new(0)
CASES.each do |code|
  ["a.method(:<<)", "b.method(:<<)", "->(v) { b << v }"].each_with_index do |cb, k|
    src = "def run(other); #{code.sub('b=[ParcelTicket.new]; ', "b=[ParcelTicket.new]; register(#{cb}); ").sub(/b = [ab]/,'poll; \0; poll')}; end"
    raise if Callback.analyze(src)[:states]
    raise if Callback.analyze(src.sub("poll;", "yield;"), closed: true)[:states]
    proof = Callback.analyze(src, closed: true)
    size, iter, read, bind, dst, guard, n, early, callback = Callback.decode(src)
    raise unless callback.take(2) == [[:bound,:a],[:bound,:b],[:cell,:b]][k]
    states = proof.fetch(:states)
    ends = proof.fetch(:ends)
    complete = proof.fetch(:cut).empty? && !ends.empty?
    verdicts = [0,1,3,20,:replace].map do |width|
      ok = complete && ends.all? do |id,target,foreign|
        next true if width == :replace || !foreign
        length = states[id][target == :a ? 3 : 4]
        cap = target == iter ? 21 : [target == :a ? size : 1,n].max + 1
        length < cap && length <= width
      end
      counts[width] += 1 if ok
      ok
    end
    resets = [:a,:b].product([false,true]).map do |dest,late|
      ok = complete && ends.all? do |id,r,dirty|
        local = states[id][2]
        write = dest == :a ? :a : local
        target = k == 2 ? local : callback[1]
        (!dirty || write == r) && !(late && target == r)
      end
      counts[[:late,late]] += 1 if ok
      ok
    end
    puts [size,iter,dst,guard,bind,n,early,read,k,*verdicts,*resets,*states.flatten].map { num(_1) }.join(" ")
  end
end
warn counts.inspect
