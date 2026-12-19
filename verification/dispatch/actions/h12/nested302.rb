require "test_helper"
require "tmpdir"
module IndependentEach302
  def loop_source?(node,parents)
    return super unless node&.type==:block
    call,args,inner=node.children
    return super unless args.children.empty? && inner&.type==:block
    other,params,exit_node=inner.children
    return super unless params.children.empty? && exit_node&.type==:break && exit_node.children.empty?
    return super unless [call,other].all? do |send|
      array,method,*rest=send.children
      send.type==:send && method==:each && rest.empty? && array&.type==:array &&
        array.children.one? && array.children.first.type==:int
    end
    false
  end
end
Sigfactory::Project.prepend(IndependentEach302) if ENV["CORE_EACH"]=="1"
source=<<~SRC
  class Hidden
    def nested = [1].each { [2].each { break } }
    def outer = [1].each { break }
    def value = [1].each { break "s" }
    def mapped = [1].map { [2].each { break } }
    def alter = [1].each { [2].each { break }; break }
    def identity = [1].each { [2].each { break } }.itself
  end
SRC
Dir.mktmpdir do |root|
  Probe.write(root,"hidden.gemspec",'Gem::Specification.new { |s| s.name = "hidden" }')
  Probe.write(root,"lib/hidden.rb",source)
  status,_,err=Shop.sigfactory(root,"init")
  raise err unless status==0
  File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
  status,_,err=Shop.sigfactory(root,"rbs")
  raise err unless status==0
  sig=File.read("#{root}/sig/sigfactory/hidden.rbs")
  expected=ENV["CORE_EACH"]=="1" ? "::Array[::Integer]" : "untyped"
  raise sig unless sig.lines.grep(/def nested:/).first.strip.end_with?("-> "+expected)
  raise sig unless sig.lines.grep(/def (alter|identity|mapped|outer|value):/).count{|l|l.strip.end_with?("-> untyped")}==5
  puts sig
end
class Normal302
  def nested = [1].each { [2].each { break } }
  def mapped = [1].map { [2].each { break } }
end
module Different302
  refine Array do
    def each
      yield self[0]
      "changed"
    end
  end
end
class Other302
  using Different302
  def nested = [1].each { [2].each { break } }
end
raise unless Normal302.new.nested==[1] && Normal302.new.mapped==[nil]
raise unless Other302.new.nested=="changed"
