require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"

root,saved,prior,methods,index,out=ARGV
raise if File.exist?(out)
facts_file="#{saved}/full/facts.json"
sha=Digest::SHA256.file(facts_file).hexdigest
ledger=JSON.parse(File.read(index))
facts=JSON.parse(File.read(facts_file))
data=JSON.parse(File.read(methods))
raise unless ledger["boot"]==sha && data["boot"]==sha
targets=data["methods"].reject { _1["result"] }.map { _1["key"] }
plans={}
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  next unless rows.any? { _1["candidates"].any? { |c| c.start_with?("::Sigfactory::Route") } }
  file="#{root}/#{path}"
  digest=Digest::SHA256.file(file).hexdigest
  raise unless facts.dig("inputs","files",path)==digest
  tree=Prism.parse_file(file)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    next unless Prism::ConstantReadNode===klass.constant_path && klass.body
    owner="::#{klass.constant_path.slice}"
    klass.body.body.grep(Prism::SingletonClassNode).each do |sc|
      next unless Prism::SelfNode===sc.expression && sc.body
      mixins=sc.body.body.grep(Prism::CallNode).select { _1.slice=="include Rails.application.routes.url_helpers" }
      next unless mixins.one?
      sc.body.body.grep(Prism::DefNode).each do |fn|
        key=[owner,true,fn.name.to_s]
        next unless targets.include?(key) && !fn.receiver && Prism::StatementsNode===fn.body
        next if fn.breadth_first_search { |n| [Prism::ReturnNode,Prism::RescueNode,Prism::EnsureNode,Prism::YieldNode,Prism::BlockNode,Prism::BreakNode].any? { _1===n } }
        call=fn.body.body.last
        next unless Prism::CallNode===call && !call.receiver && !call.block
        name=call.name.to_s
        next unless facts["route_helpers"].include?(name)
        matches=rows.select do |r|
          _,hash,start,stop,selector=r["site"]
          name==selector && hash==digest && [start["line"],start["column"],stop["line"],stop["column"]]==
            [call.location.start_line,call.location.start_column,call.location.end_line,call.location.end_column]
        end
        next unless matches.one?
        r=matches.first
        next unless r["hold"].empty? && r["original"]=="::String" && r["receiver"]=="singleton(#{owner})" &&
          ["::Sigfactory::RoutePathHelpers##{name}","::Sigfactory::RouteUrlHelpers##{name}"].include?(r["candidates"].first)
        deps=r["dependencies"]+["route:#{name}","contract:route_string","body:#{owner}.#{fn.name}"]
        next if deps.include?(ENV["REVOKE"])
        raise if plans.key?(key)
        plans[key]={site:r["site"],definition:fn.name_loc.start_offset,mixin:mixins.first.location.start_offset,
          candidate:r["candidates"].first,type:"::String",deps:}
      end
    end
  end
end
FileUtils.cp_r(prior,out)
seen=[]
Dir.glob("**/*.rbs",base:prior).each do |file|
  src=File.read("#{prior}/#{file}")
  next unless plans.keys.any? { |k| src.include?("def self.#{k.last}:") }
  raise unless data["signatures"].fetch(file)==Digest::SHA256.file("#{prior}/#{file}").hexdigest
  changes=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,true,m.name.to_s]
      next unless m.kind==:singleton && plans.key?(key)
      raise unless m.overloads.one? && !seen.include?(key)
      loc=m.overloads.first.method_type.type.return_type.location
      raise unless loc.source=="untyped"
      changes << loc.start_pos
      seen << key
    end
  end
  changes.sort.reverse_each { |pos| src[pos,7]="::String" }
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{file}",src)
end
raise unless seen.size==plans.size
File.write(out+".json",JSON.pretty_generate({verified:false,boot:sha,plans:plans.to_a,
  assumptions:["stable singleton lookup and route configuration, no overridden helpers","standard Rails named helper returns String on success, errors escape","recompute on changed route set, loader or dynamic mutation"]}))
p plans.keys
