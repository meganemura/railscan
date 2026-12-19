# frozen_string_literal: true
require_relative "delivery_state"

flow = DeliveryState.new(ARGV.first,controllers:true)
positions = JSON.parse(File.read(ARGV.last)).fetch("positions")
row = flow.rows.find { _1[:key] == ["::BatchJob",:instance,:notify] }
original = row[:node].slice
run = lambda do |source,sites=positions|
  ast = Prism.parse(source)
  raise unless ast.success?
  node = ast.value.statements.body.first
  relocated = sites.map do |(file,start,finish,name),*rest|
    next [[file,start,finish,name],*rest] unless file == row[:path] && name == "persisted?"
    shift = row[:node].location.start_line - 1
    [[file,start.merge("line"=>start["line"]-shift),finish.merge("line"=>finish["line"]-shift),name],*rest]
  end
  RescueNormal.derive(row.merge(node:node),relocated)
end
raise unless run.call(original)&.first == ["::BatchJob",:return,:notify]
raise if run.call(original,[])
["nil","return 1","false; 3","false; ensure; return nil","false; else; 1"].each do |bad|
  raise bad if run.call(original.sub("false",bad))
end
raise if run.call(original.sub("item.persisted?","item&.persisted?"))
raise unless run.call(original.sub("false","false; rescue RuntimeError; true"))
