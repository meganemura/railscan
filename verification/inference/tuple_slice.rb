# frozen_string_literal: true
require "json"
require "rbs"
require "set"
# Withdrawal from an existing proof, under unchanged tuple arity, source,
# schema, dispatch and normal-completion rules. No new external calls.
def project(nodes,root,width,index,disabled)
  seen = Set.new
  todo = [root]
  used = []
  until todo.empty?
    id = todo.pop
    next unless seen.add?(id)
    row = nodes.fetch(id)
    return if row["open"] || !row["answer"]
    todo.concat(row.fetch("deps"))
    row.fetch("seeds").each do |seed|
      cols = seed.dig("proof","columns")
      return unless cols && cols.length == width
      col = cols.fetch(index)
      key = col["fact"]&.values_at("model","column")
      return if key && disabled.include?(key)
      used << {id:,index:,col:}
    end
  end
  return if used.empty?
  {dependencies:seen.to_a,used:,types:used.map { _1[:col].fetch("type") }.uniq.sort}
end
dir = ARGV.fetch(0)
nodes = JSON.parse(File.read("#{dir}/graph.json")).fetch("nodes")
changes = JSON.parse(File.read("#{dir}/tuple.json")).fetch("changes")
keys = [%w[Order total],%w[Order customer_id]]
states = keys.size.succ.times.flat_map { keys.combination(_1).to_a }.map do |disabled|
  results = changes.filter_map do |c|
    width = c.fetch("bindings").size
    index = c.fetch("index")
    original = project(nodes,c.fetch("id"),width,index,[])
    raise unless original && original[:types].map { RBS::Parser.parse_type(_1).to_s }.uniq.sort == c.fetch("tuples").map { _1.fetch(index) }.uniq.sort
    proof = project(nodes,c.fetch("id"),width,index,disabled)
    next unless proof
    {key:c.fetch("key"),result:c.fetch("result"),proof:}
  end
  p [disabled,results.map { _1[:key].last }]
  {disabled:,results:}
end
File.write("#{dir}/slice.json",JSON.pretty_generate({verified:false,states:,requires:"original graph and tuple proofs, stable tuple widths and dispatch; withdraw read type only"}))
