# frozen_string_literal: true
require_relative "adapter_backflow"

app,input,a,b,out = ARGV
raise if File.exist?(out)
data = JSON.parse(File.read(input))
indexes = [a,b].map { ShortExits.index(_1) }
raise unless indexes.first.keys.sort==indexes.last.keys.sort
result = []
indexes.first.keys.sort.each do |path|
  s = File.read(File.join(app,path))
  raise unless data["factory_scan"][path]==Digest::SHA256.hexdigest(s)
  tree = Prism.parse(s)
  raise unless tree.success?
  nodes = [tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::CallNode).each do |call|
    next unless Prism::BlockNode === call.block
    exact = ShortExits.witness(call,path,indexes)
    syntax = AdapterBackflow.dispatch(call,path,indexes)
    status = if exact
      "full"
    elsif syntax
      "paired"
    elsif !call.closing_loc
      "open"
    else
      "unknown"
    end
    result << {path:,name:call.name,start:call.location.start_offset,finish:call.location.end_offset,status:,exact:,syntax:}
  end
end
p result.map { _1[:status] }.tally
p result.select { _1[:status]=="paired" }.map { _1[:name] }.tally.sort_by { |_,v| -v }.first(12)
File.write(out,JSON.generate({boot:data.fetch("boot"),reports:[a,b].map { Digest::SHA256.file(_1).hexdigest },result:}))
