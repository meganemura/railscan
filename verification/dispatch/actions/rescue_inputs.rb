require "digest"
require "prism"
require "json"
require "fileutils"
require "rbs"

# An argument expression can raise while preparing the rescue send.
# Infer a slot only for calls reached after successful argument evaluation.
root,prefix,saved,prior,report,dest=ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
files=JSON.parse(File.read(report))["files"].to_h { [_1["path"],_1["calls"]] }
rows=JSON.parse(File.read(prefix+".json"))
arms=Hash.new { |h,k| h[k]=[] }
Dir.glob("app/controllers/**/*.rb",base:root).each do |file|
  src=File.binread("#{root}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==facts.dig("inputs","files",file)
  Prism.parse(src).value.breadth_first_search do |n|
    if Prism::BeginNode === n && (arm=n.rescue_clause) && arm.exceptions.empty? && arm.reference && arm.statements&.body&.one?
      call=arm.statements.body.first
      if Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one? &&
         Prism::KeywordHashNode === call.arguments.arguments.first
        args=call.arguments.arguments.first.elements
        next false unless args.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
        kv=args.to_h { [_1.key.unescaped,_1.value] }
        local,expr=kv.values
        next false unless kv.size==2 && Prism::LocalVariableReadNode === local && local.name==arm.reference.name && Prism::CallNode === expr
        calls=files.fetch(file)
        at=->(node){calls.find { _1["method_name"]==node.name.to_s && _1.dig("start","line")==node.location.start_line && _1.dig("start","column")==node.location.start_column }}
        target=at.call(call)
        next false unless target && target["method_decls"]&.one?
        dep=at.call(expr)
        evidence=nil
        if !expr.receiver && facts["route_helpers"].include?(expr.name.to_s) && dep && dep["return_type"]=="::String"
          evidence=dep["method_decls"]
        elsif Prism::LocalVariableReadNode === expr.receiver && !expr.arguments && !expr.block && !expr.safe_navigation?
          first=n.statements.body.first
          next false unless Prism::LocalVariableWriteNode === first && first.name==expr.receiver.name
          lookup=first.value
          next false unless Prism::CallNode === lookup && lookup.name==:find && Prism::ConstantReadNode === lookup.receiver
          writes=[]
          n.statements.breadth_first_search { |x| writes << x if Prism::LocalVariableWriteNode === x && x.name==first.name; false }
          next false unless writes.one?
          model=facts["models"].find { _1["name"]==lookup.receiver.slice }
          next false unless model
          file_name=model["path"].delete_prefix("app/models/").sub(/\.rb$/, ".rbs")
          decl=RBS::Parser.parse_signature(File.read("#{saved}/full/sig/sigfactory/#{file_name}")).last.find { _1.name.to_s=="::"+model["name"] }
          sig=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name==expr.name && _1.kind==:instance }
          next false unless sig.one? && sig.first.overloads.all? { _1.method_type.type.return_type.to_s=="::String" }
          evidence=[first.slice,sig.first.location.source,"nil or array has no successful dispatch under this contract"]
        end
        next false unless evidence
        arms[target["method_decls"].first] << {file:,line:call.location.start_line,keys:kv.keys,evidence:,source:arm.slice}
      end
    end
    false
  end
end
changes=rows.filter_map do |r|
  key=r["owner"]+"#"+r["name"]
  paths=arms[key]
  next if paths.empty? || paths.map { _1[:keys] }.uniq.size!=1
  actual=files.flat_map { |file,list| Array(list).filter_map { |c| [file,c.dig("start","line")] if Array(c["method_decls"]).include?(key) } }
  next unless actual.tally==paths.map { _1.values_at(:file,:line) }.tally
  path="#{dest}/#{r['file']}"
  next unless File.file?(path)
  text=File.read(path)
  a,b=paths.first[:keys]
  old="private def #{r['name']}: (#{a}: untyped, #{b}: untyped)"
  next unless text.sub!(old,"private def #{r['name']}: (#{a}: ::StandardError, #{b}: ::String)")
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  {key:,paths:}
end
p changes.map { [_1[:key],_1[:paths].size] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,assumptions:["only listed private sends; bare rescue catches StandardError",
  "standard model.find, no hidden local reassignment; nil and array lack the target method; saved model and route declarations hold"]}))
