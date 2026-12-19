# frozen_string_literal: true

require "sigfactory"
rng = Random.new(1522)
flow = Sigfactory::ReceiverPaths.new({}, ->(_) { false })
names = [:x, :y, :z]
atoms = names + [true, false, nil]
parser = Steep::Source.new_parser
cache = {}
counts = Hash.new(0)
1000.times do
  states = [true, false].repeated_permutation(3).map { |values| names.zip(values).to_h }
  prefix = []
  18.times do
    a, b = names.sample(2, random: rng)
    case rng.rand(4)
    when 0
      truth = states.sample(random: rng).fetch(a)
      states.select! { _1.fetch(a) == truth }
      prefix << Sigfactory::ReceiverPaths::PathTest.new(a, truth)
    when 1
      from = atoms.sample(random: rng)
      code = "#{a} = #{from.inspect.sub(/^:/, '')}"
      states.each { |s| s[a] = from.is_a?(Symbol) ? s.fetch(from) : !!from }
    when 2
      code = "#{a},#{b}=#{b},#{a}"
      states.each { |s| s[a], s[b] = s.fetch(b), s.fetch(a) }
    else
      code = "unknown"
      states = [true, false].repeated_permutation(3).map { |values| names.zip(values).to_h }
    end
    if code
      prefix << (cache[code] ||= parser.parse(Parser::Source::Buffer.new("path", 1, source: "def run(x,y,z); #{code}; end")).children.last)
    end
    names.each do |n|
      answer = flow.send(:known_branch, prefix, n)
      counts[answer] += 1
      raise [prefix, states, n, answer].inspect unless answer.nil? || states.all? { _1.fetch(n) == answer }
    end
  end
end
p counts
