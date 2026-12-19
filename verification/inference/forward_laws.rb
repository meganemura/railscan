# frozen_string_literal: true
require "sigfactory/results"
require "set"
r = Sigfactory::Results
random = Random.new(1522)
counts = Hash.new(0)
500.times do
  names = Array.new(16) { |i| "f#{i}" }
  entry = ["::A","::B"]
  nodes = entry.product(names)
  seed = { "str" => "::String", "int" => "::Integer" }
  links = {}
  written = {}
  targets = {}
  methods = []
  made = []
  owners = names.select { random.rand(3).zero? }
  nodes.each do |id|
    o,n = id
    peer = (entry - [o]).first
    family = owners.include?(n) ? [peer] : []
    methods << r::Method.new(owner:o,name:n,singleton:false,overloaded:false,declared:false,library:nil,family:)
    to = entry.sample(random:)
    call = (names + %w[str int str int unknown]).sample(random:)
    targets[id] = [to,call]
    # Only delegates use written reader types.
    if names.include?(call) && random.rand(2).zero?
      links[id] = [to,call]
    else
      reader = "read_#{n}"
      written[[o,reader]] = to
      made << r::Delegation.new(owner:o,name:n,method:call,to:reader,allow_nil:false)
    end
  end
  entry.each { |o| seed.each { |n,t| written[[o,n]]=t } }
  # Follow each unique path to a terminal without caching assumptions.
  expected = nodes.to_h do |id|
    k=id
    seen=Set.new
    k=targets.fetch(k) while targets.key?(k) && seen.add?(k)
    [id,seed[k.last]]
  end
  loop do
    bad = nodes.select do |id|
      o,n=id
      dest=targets.fetch(id)
      expected[id] && ((owners.include?(n) && entry.any? { |alt| expected[[alt,n]] != expected[id] }) ||
        (expected.key?(dest) && !expected[dest]))
    end
    break if bad.empty?
    bad.each { |id| expected[id] = nil }
  end
  methods.shuffle!(random:)
  rows=r.decide(methods,[],forwards:links,delegations:made,written:)
  rows.each do |row|
    id=[row.owner,row.name]
    raise row.inspect unless row.type == expected.fetch(id) && (row.type || (!row.pure && row.reason))
    counts[row.type] += 1
  end
end
p counts
