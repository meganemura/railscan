require_relative "forward_catalog"
require "rubygems/package"
require "stringio"
require "zlib"
app,facts,links,calls,gemfile,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
rows=JSON.parse(pin(links,"2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068"))
sites=JSON.parse(pin(calls,"bc960432d3fc728588c4d49d01faeec0549ff8753b2d7eab2b35d041746fdd98")).take(26)
raise unless File.readlines("#{app}/Gemfile.lock").map(&:strip).include?("importmap-rails (2.0.1)")
def member(io,path)
  entries=[]
  Gem::Package::TarReader.new(io){|tar|tar.each{|e|entries<<e.read if e.full_name==path}}
  raise path unless entries.one?
  entries.first
end
data=pin(gemfile,"e739a6e70c09f797688c6983fa79567ec1edc9becc30d55b3f7cc897b1825586")
tar=member(StringIO.new(data),"data.tar.gz")
src=member(StringIO.new(Zlib.gunzip(tar)),"app/helpers/importmap/importmap_tags_helper.rb")
ast=Prism.parse(src)
raise unless ast.success? && ast.value.statements.body.one?
mod=ast.value.statements.body.first
imp="Importmap::ImportmapTagsHelper"
raise unless Prism::ModuleNode===mod && mod.constant_path.slice==imp
methods=mod.body.body.map{|d|raise unless Prism::DefNode===d && !d.receiver;d.name.to_s}
namespaces=f["namespaces"].group_by{|x|x.fetch("name")}
views=f["views"].group_by{|x|x.fetch("owner")}
sources=rows.reject{|key,_|key[1].end_with?("::_View")}.to_h{|key,_|[key.last,key[1].delete_prefix("::")]}
def hit(owner) = {found:{owner:owner}}
def cell(ns,owner,method)
  return "opaque" unless ns&.one?
  n=ns.first
  return "opaque" unless n["prepends"]==[] && n["generated_methods"]==[]
  hits=n["defined_methods"].select{|m|m["name"]==method && !m["singleton"]}
  return "absent" if hits.empty? && !n["gem_methods"].include?(method)
  return "opaque" unless hits.one? && hits.first["visibility"]=="public"
  hit(owner)
end
contexts=[]
cases=%i[raw stream locked].flat_map do |mode|
  sites.map do |site|
    method=site["method"]
    owners=site["owners"]
    if owners.empty? && mode!=:raw
      raise unless site["path"]=="app/views/leaves/_edit.html.erb"
      owners=%w[::LeafablesController ::PagesController ::PicturesController ::SectionsController]
    end
    paths=owners.map do |o|
      v=views.fetch(o)
      raise unless v.one?
      view=v.first
      names=view["helpers"]
      shadow=view["helper_methods"].any?{|m|m["name"]==method}
      cells=names.map do |name|
        if mode==:locked && name==imp
          methods.include?(method) ? hit(name) : "absent"
        else
          cell(namespaces[name],name,method)
        end
      end
      contexts<<[site["path"],site["offset"],o,method,names,cells] if mode==:locked
      [shadow ? "opaque" : "absent"]+cells
    end
    {expected:sources.fetch(method),contexts:paths}
  end
end
final=cases.last(26)
bad=final.flat_map do |row|
  ["opaque",hit("Other")].map{|x|row.merge(contexts:[[x]+row[:contexts].first]+row[:contexts].drop(1))}
end
Dir.mkdir(out)
File.write("#{out}/sources.json",JSON.generate([contexts,methods]))
path="#{out}/cases.json"
File.write(path,JSON.generate(cases+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/HelperLookup.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
verdict=JSON.parse(log.lines.last)
raise unless verdict.length==130 && verdict.last(52).none?
p [contexts.size,verdict.first(78).each_slice(26).map{|s|s.count(true)}]
p sites.zip(verdict[52,26]).reject(&:last).map{|s,_|s["method"]}.tally
