require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"

# Unknown receiver: cover every same-selector write. No negative inference
# from an empty call list. A reader may run before any write.
module AccessorFlow
  module_function
  def derive(writes,barriers)
    return unless barriers.empty? && !writes.empty?
    types=writes.map { _1[:type] }.uniq
    return unless types.size==1 && types.first
    ["#{types.first}?",types.first]
  end

  def scan(tree,path,names,macros,checker,writes,barriers)
    labels=[]
    if path.start_with?("spec/")
      tree.value.breadth_first_search do |call|
        if Prism::CallNode===call && !call.receiver && %i[describe scenario].include?(call.name) && call.block && call.arguments&.arguments&.one?
          label=call.arguments.arguments.first
          labels << label.location.start_offset if Prism::StringNode===label
        end
        false
      end
    end
    tree.value.breadth_first_search do |n|
      if Prism::CallNode===n && %i[instance_variable_set remove_instance_variable].include?(n.name)
        arg=n.arguments&.arguments&.first
        possible=if Prism::StringNode===arg || Prism::SymbolNode===arg
          names & [arg.unescaped.delete_prefix("@")]
        else
          names
        end
        possible.each { |name| barriers[name] << [path,n.location.start_line,"reflective ivar write"] }
      end
      if Prism::CallNode===n && names.include?(n.name.to_s.delete_suffix("=")) && n.name.to_s.end_with?("=")
        name=n.name.to_s.delete_suffix("=")
        rhs=n.arguments&.arguments
        value=rhs.first if rhs&.one?
        loc=n.location
        key=[path,loc.start_line,loc.start_column,loc.end_line,loc.end_column,n.name.to_s]
        calls=checker.fetch(key,[])
        type=case value
        when Prism::TrueNode,Prism::FalseNode then "bool"
        when Prism::StringNode,Prism::InterpolatedStringNode then "::String"
        when Prism::IntegerNode then "::Integer"
        when Prism::CallNode
          group=checker.fetch([path,value.location.start_line,value.location.start_column,value.location.end_line,value.location.end_column,value.name.to_s],[])
          if group.one? && group.first["kind"]=="typed" && group.first["method_decls"]&.one?
            inner=group.first["return_type"]
            inner if inner&.match?(/\A::[A-Z]\w*(::[A-Z]\w*)*\z/) && calls.one? && calls.first.dig("arguments",0,"type")==inner
          end
        end
        writes[name] << {key:,type:,decls:calls.flat_map { Array(_1["method_decls"]) },rhs:group&.first&.dig("method_decls")}
      elsif Prism::SymbolNode===n || Prism::StringNode===n
        name=n.unescaped.delete_suffix("=")
        if names.include?(name) && !labels.include?(n.location.start_offset) && !macros.include?([path,n.location.start_offset])
          barriers[name] << [path,n.location.start_line,"possible indirect key"]
        end
      elsif n.respond_to?(:write_name) && names.include?(n.write_name.to_s.delete_suffix("="))
        barriers[n.write_name.to_s.delete_suffix("=")] << [path,n.location.start_line,"compound write"]
      elsif n.respond_to?(:name) && n.name
        name=n.name.to_s
        if name.start_with?("@") && names.include?(name[1..]) && !n.is_a?(Prism::InstanceVariableReadNode)
          barriers[name[1..]] << [path,n.location.start_line,"direct ivar change"]
        elsif n.type.to_s.start_with?("call_") && !n.is_a?(Prism::CallNode) && names.include?(name.delete_suffix("="))
          barriers[name.delete_suffix("=")] << [path,n.location.start_line,"other write"]
        end
      end
      false
    end
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,writer,run,out=ARGV
  raise if File.exist?(out)
  ledger=JSON.parse(File.read(methods))
  proof=JSON.parse(File.read(writer))
  raise unless ledger["boot"]==proof["boot"] && proof["verified"]==false
  [prior,"#{run}/sig/sigfactory"].each do |dir|
    actual=Dir.glob("**/*.rbs",base:dir).to_h { [_1,Digest::SHA256.file("#{dir}/#{_1}").hexdigest] }
    raise "signature provenance" unless ledger.fetch("signatures")==actual
  end
  table=ledger["methods"].to_h { [_1["key"],_1] }
  plans=proof["plans"].select do |(o,s,n),w|
    r=table[[o,s,n.delete_suffix("=")]]
    w["macro"]=="attr_accessor" && r && !r["result"]
  end
  names=plans.map { |k,w| k.last.delete_suffix("=") }.uniq
  macros=plans.map { |k,w| w.values_at("path","byte") }
  checker=Hash.new { |h,k| h[k]=[] }
  JSON.parse(File.read("#{run}/after.json"))["files"].each do |f|
    Array(f["calls"]).each do |c|
      a,b=c.values_at("start","end")
      checker[[f["path"],a["line"],a["column"],b["line"],b["column"],c["method_name"]]] << c
    end
  end
  sources=JSON.parse(File.read("#{run}/sources.json"))
  writes,barriers=2.times.map { Hash.new { |h,k| h[k]=[] } }
  sources.each do |path,sha|
    file="#{root}/#{path}"
    raise path unless Digest::SHA256.file(file).hexdigest==sha
    tree=Prism.parse_file(file)
    raise path unless tree.success?
    AccessorFlow.scan(tree,path,names,macros,checker,writes,barriers)
  end
  outside={}
  Dir.glob("{app,config,lib,test,spec,extras,script}/**/*",base:root).each do |path|
    next if sources.key?(path) || !path.match?(/\.(erb|rb|rake|haml|slim|builder|jbuilder)\z/) || !File.file?("#{root}/#{path}")
    text=File.binread("#{root}/#{path}")
    outside[path]=Digest::SHA256.hexdigest(text)
    mentioned=names.select { text.include?(_1) }
    if path.end_with?(".rake",".rb") && mentioned.any?
      trial=Prism.parse_file("#{root}/#{path}")
      if trial.success?
        AccessorFlow.scan(trial,path,mentioned,[],checker,writes,barriers)
        next
      end
    end
    mentioned.each do |name|
      if path.end_with?(".erb")
        residual=text.gsub(/\.#{Regexp.escape(name)}(?=\s*(?:%>|&&(?![=])))/,"")
        next unless residual.include?(name)
      end
      barriers[name] << [path,nil,"unindexed reference"]
    end
  end
  rows=plans.map do |(o,s,n),w|
    name=n.delete_suffix("=")
    raise unless sources.fetch(w["path"])==w["sha"]
    types=AccessorFlow.derive(writes[name],barriers[name])
    deps=w["deps"]+writes[name].flat_map { |write| ["source:#{write[:key].first}",*Array(write[:rhs]).map { |decl| "result:#{decl}" }] }.uniq+["writes:#{name}","lookup:#{o}:#{name}","body:#{o}##{name}"]
    types=nil if deps.include?(ENV["REVOKE"])
    {key:[o,s,name],types:,file:w["file"],deps:,writes:writes[name],held:barriers[name]}
  end
  FileUtils.cp_r(prior,out)
  rows.select { _1[:types] }.group_by { _1[:file] }.each do |file,items|
    src=File.read("#{prior}/#{file}")
    raise unless Digest::SHA256.hexdigest(src)==ledger["signatures"].fetch(file)
    decls=RBS::Parser.parse_signature(src).last
    edits=[]
    items.each do |r|
      o,_,name=r[:key]
      members=decls.select { _1.respond_to?(:members) && _1.name.to_s==o }.flat_map(&:members)
      [name,name+"="].each_with_index do |label,i|
        ms=members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==label && _1.kind==:instance }
        raise unless ms.one? && ms.first.overloads.one?
        loc=ms.first.overloads.first.method_type.location
        if i.zero?
          raise unless loc.source=="() ?{ (?) -> untyped } -> untyped"
          replacement="() ?{ (?) -> untyped } -> #{r[:types].first}"
        else
          raise unless loc.source=="[Value] (Value) ?{ (?) -> untyped } -> Value"
          replacement="(#{r[:types].last}) ?{ (?) -> untyped } -> #{r[:types].last}"
        end
        edits << [loc.start_pos,loc.end_pos,replacement]
      end
      table.fetch(r[:key])["result"]=true
    end
    edits.sort.reverse_each { |a,b,v| src[a...b]=v }
    RBS::Parser.parse_signature(src)
    File.write("#{out}/#{file}",src)
    ledger["signatures"][file]=Digest::SHA256.hexdigest(src)
  end
  File.write(out+".json",JSON.generate({boot:ledger["boot"],verified:false,sources:,outside:,rows:,
    assumptions:["standard RSpec description labels and ERB reads, standard unmodified accessors; all writes indexed including aliases and descendants","no extra mass assignment, dynamic ivar writes, external calls or deserialized state","stable normal RHS contracts; re-evaluate on changed sources, lookup, writer set or reload"]}))
  File.write(out+"-methods.json",JSON.generate(ledger))
  p rows.filter_map { |r| [r[:key],r[:types]] if r[:types] }
end
