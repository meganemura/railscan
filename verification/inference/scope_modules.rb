# frozen_string_literal: true
require "fileutils"
require "json"
require "rbs"

app,source,target = ARGV
raise if File.exist?(target)
FileUtils.cp_r(source,target)
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json"))["models"]
specs = {
  "Named"=>["all","(?all_queries: untyped) ?{ (untyped) -> untyped } -> Relation"],
  "Default"=>["unscoped","[A] () { () -> A } -> A\n              | () -> Relation"]
}
ledger = []
specs.each do |part,(selector,signature)|
  mod = "::ActiveRecord::Scoping::#{part}::ClassMethods"
  file = "#{target}/sig/active_record/scoping/#{part.downcase}/class_methods.rbs"
  original = File.read(file)
  old = original.lines.grep(/^  def #{selector}:/)
  raise unless old.one? && old.first.end_with?("-> untyped\n")
  content = original.sub("module #{mod}","module #{mod}[out Relation]").sub(old.first,"  def #{selector}: #{signature}\n")
  RBS::Parser.parse_signature(content)
  File.write(file,content)
  base = "#{target}/sig/active_record/base.rbs"
  text = File.read(base)
  raise unless text.sub!("extend #{mod}\n","extend #{mod}[untyped]\n")
  File.write(base,text)
  ledger << {mod:,selector:,signature:,previous:old.first}
end
bound = []
Dir["#{target}/sig/**/*.rbs"].each do |file|
  text = File.read(file)
  next unless text.include?("::ActiveRecord_Relation <")
  models.each do |m|
    model = m["name"]
    next unless text.include?("class ::#{model}::ActiveRecord_Relation <")
    header = text.lines.find { _1.start_with?("class ::#{model} <") }
    next unless header
    additions = ledger.map { "  extend #{_1[:mod]}[::#{model}::ActiveRecord_Relation]\n" }
    raise if additions.any? { text.include?(_1) }
    text.sub!(header,header+additions.join)
    bound << m.slice("name","superclass","path","table")
  end
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write("#{target}/scopes.json",JSON.pretty_generate({verified:false,ledger:,bound:,
  assumes:"ordinary Rails Model.all and unscoped, no overriding scope delegates, current scope compatible with receiver, normal block completion returns block value",
  revoke:"invalidate on ancestry, scope, dispatch, registration or block changes"}))
p bound.map { _1["name"] }
