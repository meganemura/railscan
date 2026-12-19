# frozen_string_literal: true
require_relative "inventory"
require "fileutils"

root,source,out,*lost = ARGV
idx = Inventory.index(source)
facts = "#{root}/.sigfactory/facts.json"
helpers = JSON.parse(File.read(facts)).fetch("route_helpers")
def only(idx,key)
  matches = idx.fetch(key)
  raise key.inspect unless matches.one? && matches.first.last.overloads.one?
  matches.first.last.overloads.first.method_type.type.return_type.to_s
end
app = only(idx,["::Rails",:singleton,:application])
raise app unless app.match?(/\A::\w+(?:::\w+)*\z/)
raise app unless idx[[app,:instance,:routes]].empty?
raise unless only(idx,["::Rails::Engine",:instance,:routes]) == "untyped"
raise unless only(idx,["::ActionDispatch::Routing::RouteSet",:instance,:url_helpers]) == "untyped"
files = Dir["#{source}/**/*.rbs"].select { |f| File.readlines(f).map(&:strip).include?("class #{app} < ::Rails::Application") }
raise unless files.one?
modules = %w[::Sigfactory::RoutePathHelpers ::Sigfactory::RouteUrlHelpers]
selectors = modules.flat_map do |mod|
  names = idx.keys.select { |owner,kind,_| owner == mod && kind == :instance }
  raise if names.empty?
  names.map do |key|
    raise key.inspect unless only(idx,key) == "::String" && helpers.include?(key.last.to_s)
    key.last.to_s
  end
end
deps = ["application/#{app}","default url_helpers","stable route set",*selectors.map { "route/#{_1}" }]
Dir.mkdir(out)
FileUtils.cp_r(source,"#{out}/sig")
File.write("#{out}/route.json",JSON.pretty_generate({deps:deps,lost:lost,verified:false,
  facts:Digest::SHA256.file(facts).hexdigest,source:Digest::SHA256.file(files.first).hexdigest,
  requires:["standard routes on this application only","zero argument url_helpers returns module with generated routes",
    "all current calls use default helper options","ordinary public route dispatch"]}))
exit unless (deps & lost).empty?
file = "#{out}/sig/research_route_set.rbs"
text = <<~RBS
  # Conditional research signature for the booted application only.
  interface ::_ApplicationRouteSet
    def url_helpers: () -> (::Module & #{modules.join(" & ")})
  end
  class #{app}
    def routes: () -> (::ActionDispatch::Routing::RouteSet & ::_ApplicationRouteSet)
  end
RBS
RBS::Parser.parse_signature(text)
File.open(file,"wx") { _1.write(text) }
