# frozen_string_literal: true
require_relative "aligned_exit"

app,dir,ledger,rel,out = ARGV
data = JSON.parse(File.read(ledger))
texts = data.fetch("sources").map do |path,digest|
  src = File.read(File.join(app,path))
  raise path unless Digest::SHA256.hexdigest(src)==digest
  src
end
sig = File.read(File.join(dir,rel))
parents = data["evidence"].select { |e| e.dig("origin","virtual_input","guard") && e["after"].start_with?("  def ") && sig.lines.map(&:chomp).include?(e["after"]) }
raise unless parents.one?
parent = parents.first
input = parent["origin"]["virtual_input"]
fn = RBS::Parser.parse_signature(sig).last.first.members.grep(RBS::AST::Members::MethodDefinition).find { _1.name.to_s==parent["key"].last }
raise unless fn.overloads.one?
type = fn.overloads.first.method_type.type.optional_keywords.fetch(input["keyword"].to_sym).type.to_s
raise unless type == "::ActionController::Parameters | ::Hash[::Symbol, ::String]"
source = parent["key"]
input.fetch("guard").each do |edge|
  key = edge.fetch("dispatch")
  name = key.last
  raise "caller" unless texts.sum { _1.scan(/(?<!\w)#{Regexp.escape(name)}(?!\w)/).size } == 2
  old = sig.lines.map(&:chomp).select { _1.start_with?("  private def #{name}: (untyped #{edge.fetch('param')}) ") }
  raise unless old.one?
  old = old.first
  entry = data["evidence"].find { _1["key"] == key }
  unless entry
    entry = {"key"=>key,"boot"=>data.fetch("boot"),"before"=>old,"after"=>old,"origin"=>{}}
    data["evidence"] << entry
  end
  raise unless old.end_with?(entry["after"])
  fresh = old.sub("(untyped ","((#{type}) ")
  entry["after"] = entry["after"].sub("(untyped ","((#{type}) ")
  entry["origin"]["guard_input"] = {dispatch:source,site:edge.fetch("site"),block:edge["block"],assumes:"private direct calls exhaustive; standard nonmutating select, stable comparison and no writes through aliases. Withdraw on changed host, caller, body, or lookup."}
  sig = sig.sub(old,fresh)
  source = key
  puts fresh
end
raise if File.exist?(out)
FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
File.write(File.join(out,rel),sig)
File.write(out+".json",JSON.generate(data))
