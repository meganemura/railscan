require_relative "transfer"

# Construct matching Ruby and Setup commands from one scenario. Inlining add
# requires fixed dispatch, a plain first formal and no other body effects.
counts = Hash.new(0)
File.open("tmp/effects3/Aliases.lean","w") do |out|
  out.puts "import Idle", "open Yield.Setup"
  setup = {
    "b=a" => ".copy true false",
    "b=a; a=[Token.new]" => ".copy true false,.alloc false [.token]",
    "b=a; b=[Token.new]" => ".copy true false,.alloc true [.token]"
  }
  setup.keys.product(%w[a b], %w[a b], [0,1,2], %w[other Token.new]).each_with_index do |(pre,read,dst,len,value),i|
    code = "#{pre}; #{read}.each { |x| consume(x); add(#{dst},#{value}) if #{dst}.length == #{len} }"
    src = program(code)
    path = EffectPath.new(table(src)).run(:start,:external,:true)
    seen = path[:events].select { _1.first == :observe }.map(&:last)
    raise code unless [:normal,seen] == runtime(src,:start,:external,true) && !path[:gap]
    keep = report(src, "joint#{i}", [path], :Token)
    same = pre == "b=a" || read == dst
    raise code unless keep == !(same && len == 1 && value == "other")
    approved = !same || value != "other" || len.zero?
    raise if approved && !keep
    counts[[keep,approved]] += 1
    d = dst == "b"
    tag = value == "other" ? ".external" : ".token"
    out.puts "example : approve (setup [.token] [] [#{setup.fetch(pre)}]) #{read == 'b'} " \
      "[⟨#{d},#{tag},some (#{d},#{len})⟩] = #{approved} := by decide +kernel"
    out.puts "example : EffectPath.accepts (setup [.token] [] [#{setup.fetch(pre)}]) #{read == 'b'} " \
      "[⟨#{d},#{tag},some (#{d},#{len})⟩] = #{keep} := by decide +kernel"
  end
end
warn counts.inspect

File.open("tmp/effects3/Aliases.lean","a") do |out|
  pair = [
    ["add(a,other) if a.length == 2", "⟨false,.external,some (false,2)⟩"],
    ["add(b,Token.new) if b.length == 1", "⟨true,.token,some (true,1)⟩"]
  ]
  pair.permutation.each_with_index do |ops, i|
    body, actions = ops.transpose
    src = program("a.each { |x| consume(x); #{body.join('; ')} }")
    path = EffectPath.new(table(src)).run(:start,:external,:true)
    seen = path[:events].select { _1.first == :observe }.map(&:last)
    raise unless runtime(src,:start,:external,true) == [:normal,seen] &&
      seen == [[:constructor,:Token],[:constructor,:Token],:external] && !path[:gap]
    raise if report(src,"activated#{i}",[path],:Token)
    out.puts "example : EffectPath.accepts (setup [.token] [] [.copy true false]) false " \
      "[#{actions.join(',')}] = false := by decide +kernel"
  end
end
