# frozen_string_literal: true

require "fileutils"
require File.expand_path("verification/derive/inventory")

root,source,dest = ARGV
raise if File.exist?(dest)
index = Inventory.index(source)
facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
app = index.fetch(["::Rails",:singleton,:application])
raise unless app.one? && app.first.last.overloads.one?
type = app.first.last.overloads.first.method_type.type.return_type
raise unless type.is_a?(RBS::Types::ClassInstance)
klass = type.name.to_s
raise if index.key?([klass,:instance,:routes])
names = %w[::Sigfactory::RoutePathHelpers ::Sigfactory::RouteUrlHelpers]
helpers = index.keys.select { |owner,kind,_| names.include?(owner) && kind == :instance }.map { _1.last.to_s }
raise unless helpers.any? && (helpers - facts.fetch("route_helpers")).empty?
path = "#{root}/config/routes.rb"
evidence = {verified:false,klass:,helpers:,source:Digest::SHA256.file(path).hexdigest,
  premises:["stable application, route set and generated named helpers",
            "zero-argument routes returns the application RouteSet",
            "zero-argument url_helpers exposes a Module with path and URL helpers",
            "same effective route set for every receiver of this application class"],
  revoke:"invalidate on reload or change to app, route set or generated helpers"}
text = <<~RBS
  interface ::_ApplicationRoutes
    def url_helpers: () -> (::Module & #{names.join(" & ")})
                   | (untyped supports_path) ?{ (untyped) -> untyped } -> untyped
  end
  class #{klass}
    def routes: () ?{ (untyped) -> untyped } -> (::ActionDispatch::Routing::RouteSet & ::_ApplicationRoutes)
  end
RBS
RBS::Parser.parse_signature(text)
FileUtils.mkdir_p(dest)
FileUtils.cp_r(source,"#{dest}/sig")
File.open("#{dest}/sig/conditional_routes.rbs","wx") { _1.write(text) }
File.write("#{dest}/routes.json",JSON.pretty_generate(evidence))
