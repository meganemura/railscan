# frozen_string_literal: true

require "digest"
require "tmpdir"
require "active_support/core_ext/object/try"

def pinned(path, blob)
  s = File.binread(path)
  raise path unless Digest::SHA1.hexdigest("blob #{s.bytesize}\0#{s}") == blob
  s
end

base = ARGV.fetch(0)
proof = pinned("#{base}/proof.rb","00b989424ee45b138df846287f486c522e2fee27")
paths = pinned("#{base}/paths.rb","4506cf0fe8ec8a41d3552fea43963544ca431071")
experiment = pinned("#{base}/experiment.rb","657651c9e3a524dbf169d508022e57b0553c8928")
graph = pinned(ARGV.fetch(1),"a8d1f64a386e3a8f20b3ca741d15e8d3030ed356")
Dir.mktmpdir do |dir|
  File.write("#{dir}/result_graph.rb",graph)
  File.write("#{dir}/proof.rb",proof.sub("../../../tmp/two/result_graph","result_graph"))
  File.write("#{dir}/paths.rb",paths)
  require "#{dir}/paths.rb"
end
# Load only the pinned producer's template and MRI harness.
eval(experiment[/^RESULTS = .*?(?=^return unless)/m], TOPLEVEL_BINDING)
facts = Late::REQUIRED + [Late::FORWARD]
puts "import Lifetime\nopen Mutable Mutable.Delivery Observer"
counts = Hash.new(0)
rows = {}
controls = Hash.new { |h,k| h[k] = [] }
["each","try!(:each)"].each do |forward|
  corpus(forward).each_with_index do |src,i|
    [:immediate,:delayed,:replay].product([1,2,3],[true,false]).each do |kind,n,unwrap|
      host = Late.host(kind).sub("result << self << self","result" + " << self"*n)
      host = host.sub("result = result.first if result.first.is_a?(Array); ","") unless unwrap
      checker = LatePaths.new(src,host)
      report = checker.check(facts:)
      raise "entry" if LatePaths.new(src,host).check(facts:[])[:keep]
      raise "source" unless report[:sha] == [src,host].map { Digest::SHA256.hexdigest(_1) }
      ev = report.fetch(:events)
      inv = ev.select { _1.first == :invoke }
      writes = ev.select { _1.first == :write }
      raise "event inventory" unless inv.one? && writes.size <= 1 && ev.last.first == :read
      id = inv.first[3]
      write = if writes.empty?
        "none"
      else
        _,stage,_,target,depth,count = writes.first
        raise "stage" unless [:registration,:delivery].include?(stage)
        "some (#{stage == :registration},#{target},#{depth},#{count})"
      end
      vs = exercise(src,host).map { _1 == :ticket ? ".token" : ".external" }
      plan = "⟨#{i/4},#{i%4>=2},#{i.odd?},.#{kind},#{n},#{unwrap}⟩"
      peer = "⟨#{id ? "some #{id}" : "none"},#{write},#{ev.last[1]},[#{vs.join(',')}],#{report[:keep]}⟩"
      raise "forward" if rows.key?(plan) && rows[plan] != peer
      rows[plan] = peer
      controls[i] << report[:keep] if forward == "each"
      counts[[forward,kind,n,unwrap]] += 1 if report[:keep]
    end
    [:binding,:both].each do |k|
      raise "binding" if LatePaths.new(src,Late.host(k)).check(facts:)[:keep]
    end
  end
end
raise "missing cases" unless rows.size == 864
warn counts.select { |(f,_,_,u),_| f == "each" && u }.inspect
rows.each do |p,r|
  puts "example : validate true #{p} #{r} = true := by decide +kernel"
end
warn "safe across all 18 alternatives: #{controls.values.count(&:all?)}"
rows.values.each_slice(18).with_index do |rs,i|
  puts "example : immune ⟨#{i/4},#{i%4>=2},#{i.odd?},.immediate,0,false⟩ = #{controls.fetch(i).all?} := by decide +kernel"
  puts "example : trial #{i} [#{rs.join(',')}] #{controls.fetch(i).all?} = true := by decide +kernel"
end

if File.exist?("#{base}/epochs.rb")
  f = pinned("#{base}/forward.rb","afbabb8656efe34085387c430381a858f22c384f")
  e = pinned("#{base}/epochs.rb","866458b84f993561db6a78297bad83317bc292af")
  # The rest of each script is a command-line driver.
  [f,e].each do |s|
    eval(s.split(/^return unless \$PROGRAM_NAME/).first.gsub(/^require_relative .*$/, ""),TOPLEVEL_BINDING)
  end
  puts "open Mutable.Delivery.Epoch"
  robust = 0
  corpus("try!(:each)").each_with_index do |src,i|
    plan = "⟨#{i/4},#{i%4>=2},#{i.odd?},.immediate,0,false⟩"
    results = {closed: :ordinary,permanent: :persistent,temporary: :temporary,transient_send: :send}.map do |k,m|
      r = Epoch.probe(src,k)
      raise "missing link" unless r[:links]
      puts "example : matchesReference .#{m} = #{r[:same]} ∧ outcome #{plan} .#{m} = #{r[:safe]} := by decide +kernel"
      r[:safe]
    end
    robust += 1 if results.all?
    puts "example : allowed true #{plan} = #{results.all?} ∧ allowed false #{plan} = false := by decide +kernel"
  end
  warn "safe across four bounded modes: #{robust}"
end

# The two callers supply the same array at registration. Only the
# saved capability differs: the object, or the cell that can be rebound.
stats = Hash.new(0)
["each","try!(:each)"].each do |forward|
  corpus(forward).each_with_index do |src,i|
    {"block.binding.local_variable_get(:a)" => "@old",
     "block" => "@old.binding.local_variable_get(:a)"}.each do |stored,target|
      host = "class Feed; def each(&block); @old = #{stored}; nil; end; def fire; #{target} << self; end; end"
      out = exercise(src,host)
      stats[[forward,target]] += 1 if out.all?(:ticket)
      reset = i%4 >= 2
      pop = i.odd?
      op = target == "@old" ? ".edit true (.push .outside)" : ".copy true false,.edit true (.push .outside)"
      tags = out.map { |v| v == :ticket ? ".token" : ".external" }
      puts "example : final (Lifetime.run #{reset} #{pop} [] [#{op}]) = [#{tags.join(',')}] := by decide +kernel"
      raise "escaped cell" if out.all?(:ticket) != (reset && target == "@old")
    end
  end
end
warn stats.inspect
