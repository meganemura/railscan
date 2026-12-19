# frozen_string_literal: true
require_relative "batch_cache"
ARGV.each do |path|
  a,_,c,_,e = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  previous = c["second"]["calls"].map { _1.transform_keys(&:to_sym) }
  current = e["third"]["calls"].map { _1.transform_keys(&:to_sym) }
  classes = Prism.parse(a["source"]).value.statements.body
  klass = classes.last
  fn = klass.body.body.find { _1.name == :entry }
  methods = classes[-2].body.body.grep(Prism::DefNode)
  producer = methods.find { _1.name == :selected }
  model,boot = a.values_at("model","boot")
  fact = BatchFold.derive(producer,model,rows,boot)
  cache = BatchCache.derive(klass,:@items,{selected:fact},previous)
  replay = lambda do |defs=methods,id=boot,before=rows,after=current|
    BatchCache.entry(klass,fn,cache,defs,model,id,before,after)
  end
  raise unless replay.call.fetch(:result).end_with?("?")
  raise if replay.call(methods,"different")
  raise if replay.call(methods+[producer])
  raise if replay.call(methods,boot,rows.reject { _1[:name] == "sku" })
  %w[selected []].each do |name|
    raise if replay.call(methods,boot,rows,current.reject { _1[:name] == name })
  end
  model.fetch("attributes").find { _1["name"] == "sku" }["reads"] = "::Money?"
  raise if replay.call
end
