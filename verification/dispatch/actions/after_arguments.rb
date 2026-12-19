require_relative "forward_exit"
require_relative "guarded_lookup"

# Fixed-source experiment. Only the entry set is conditional; no visibility inference.
def lookup_type(expr,c,resolve,models)
  case expr
  when Prism::IfNode
    return unless Prism::ElseNode===expr.subsequent
    choices=[expr.statements,expr.subsequent.statements].map { lookup_type(_1.body.last,c,resolve,models) }
    choices.first if choices.uniq.one?
  when Prism::CallNode
    if !expr.receiver
      fn=resolve.call(c,expr.name.to_s)
      return unless fn
      t=guarded_lookup(fn,models.keys)
      return t.first.delete_prefix("::").delete_suffix("?") if t
      last=fn.body.body.last
      if Prism::LocalVariableReadNode===last
        init=fn.body.body.first
        return unless Prism::LocalVariableWriteNode===init && init.name==last.name &&
          fn.body.body[1].slice.include?("||=") && fn.body.body[2].slice.include?("#{last.name}.current_vote =")
        last=init.value
      end
      return unless Prism::CallNode===last && last.name==:find_by
      return lookup_type(last,c,resolve,models)
    end
    if expr.name==:build && Prism::CallNode===expr.receiver
      matches=models.values.flat_map { _1["associations"] }.select { _1["name"]==expr.receiver.name.to_s && _1["collection"] }.map { _1["model"] }.uniq
      return matches.first if matches.one?
    end
    return unless %i[first first! new find_by].include?(expr.name) && !expr.block
    base=expr.receiver
    base=base.receiver while Prism::CallNode===base && %i[preload where].include?(base.name)
    base.slice if Prism::ConstantReadNode===base && models.key?(base.slice)
  end
end

root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
index=JSON.parse(File.read(prefix+".json"))
trees={}
sources={}
Dir.glob("app/controllers/**/*.rb",base:root).each do |path|
  src=File.binread("#{root}/#{path}")
  sources[path]=Digest::SHA256.hexdigest(src)
  raise path unless sources[path]==facts.dig("inputs","files",path)
  parsed=Prism.parse(src)
  raise path unless parsed.success?
  trees[path]=parsed.value
end
controllers=facts["controllers"].to_h { [_1["name"],_1] }
models=facts["models"].to_h { [_1["name"],_1] }
resolve=lambda do |c,name|
  site=c.dig("defined",name) or next
  matches=all(trees.fetch(site["path"]),Prism::DefNode).select { _1.name.to_s==name && _1.location.start_line==site["line"] }
  matches.first if matches.one?
end
FileUtils.cp_r(prior,dest)
result=index.filter_map do |r|
  next unless r["match"] && r["old"]=="::Array[::Story] | ::Array[untyped] | nil"
  name=r["name"]
  fn=resolve.call(controllers.fetch(r["owner"]),name)
  next unless fn && fn.name_loc.start_offset==r["byte"]
  guard,choose,iterate=fn.body.body
  arg=fn.parameters.requireds.first.name
  next unless guard.slice=="return if !#{arg}" && Prism::LocalVariableWriteNode===choose &&
    choose.value.subsequent.statements.slice=="[#{arg}]" && iterate.receiver.slice==choose.name.to_s &&
    iterate.name==:each && all(iterate,Prism::BreakNode).empty? && all(iterate,Prism::ReturnNode).empty?
  base=choose.value.statements.body.first
  base=base.receiver while Prism::CallNode===base && %i[preload or where].include?(base.name)
  model=base.slice
  next unless models[model] && models[model]["attributes"].any? { _1["name"]=="id" && _1["reads"]=="::Integer" }
  calls=[]
  trees.each do |path,tree|
    all(tree,Prism::CallNode).select { _1.name.to_s==name }.each do |call|
      parent=all(tree,Prism::ClassNode).find { |k| k.body.body.any? { |x| Prism::CallNode===x && x.name==:after_action && x.block&.body&.body==[call] } }
      raise "unclassified entry" unless parent && !call.receiver
      c=controllers.fetch("::"+parent.constant_path.slice)
      raise unless c.dig("defined",name)==r.slice("path","line")
      cb=parent.body.body.find { |x| Prism::CallNode===x && x.name==:after_action && x.block&.body&.body==[call] }
      actions=cb.arguments.arguments.first.elements.first.value.elements.map(&:unescaped)
      raise unless (actions-c["actions"]).empty?
      value,kw=call.arguments.arguments
      ivar=Prism::CallNode===value ? value.receiver : value
      raise unless Prism::InstanceVariableReadNode===ivar
      opts=kw ? kw.elements.to_h { [_1.key.unescaped,_1.value.slice] } : {}
      raise unless call.arguments.arguments.size<=2 && (opts.keys-%w[is_moderator topic_story_ids_was]).empty? &&
        opts.fetch("is_moderator","false").match?(/\A(true|false)\z/)
      if (ids=opts["topic_story_ids_was"])
        before=parent.body.body.grep(Prism::CallNode).find { _1.name==:before_action && _1.block&.body&.slice=="#{ids} = #{ivar.slice}.topic.stories.ids" }
        raise unless before && before.arguments.slice==cb.arguments.slice &&
          models.fetch(model)["associations"].any? { _1["name"]=="topic" && _1["model"]=="Topic" } &&
          models.fetch("Topic")["associations"].any? { _1["name"]=="stories" && _1["model"]==model }
      end
      origins=actions.map do |entry|
        callbacks=c["callbacks"].select { |a| a["method"] && (!a["only"] || a["only"].include?(entry)) && !a["except"].include?(entry) }
        defs=(callbacks.map { _1["method"] }+[entry]).filter_map { resolve.call(c,_1) }
        writes=defs.flat_map { all(_1,Prism::InstanceVariableWriteNode) }.select { _1.name==ivar.name }
        paths=writes.map do |write|
          source=lookup_type(write.value,c,resolve,models)
          raise write.slice unless source
          out=if Prism::CallNode===value
            models.fetch(source)["associations"].find { _1["name"]==value.name.to_s && !_1["collection"] }&.fetch("model")
          else source end
          raise unless out==model
          {line:write.location.start_line,source:,out:,assignment:write.slice}
        end
        raise entry if paths.empty?
        {entry:,paths:}
      end
      calls<<{path:,byte:call.location.start_offset,owner:c["name"],opts:,origins:,value:value.slice,
        nil_receiver:Prism::CallNode===value && !value.safe_navigation? ? "raises before entry" : "early return nil"}
    end
  end
  raise unless calls.size==4
  proof={calls:,public_hosts:controllers.values.count { _1["actions"].include?(name) },
    routes:facts["routes"].count { _1["action"]==name }}
  next if proof[:routes]>0 || ENV["ENTRY"]!="callbacks"
  path="#{dest}/#{r["file"]}"
  text=File.read(path)
  line=text.lines.find { _1.start_with?("  def #{name}: ") }
  updated=line.sub("untyped #{arg}","::#{model}? #{arg}").sub("?is_moderator: untyped","?is_moderator: bool")
    .sub("?topic_story_ids_was: untyped","?topic_story_ids_was: ::Array[::Integer?]")
    .sub("(::Array[::#{model}] | ::Array[untyped] | nil)","::Array[::#{model}]?")
  text.sub!(line,updated)
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  r.slice("name","owner","path","byte").merge(proof:,updated:)
end
p result.map { [_1[:proof][:public_hosts],_1[:proof][:calls].map { |c| c[:origins].size },_1[:updated]] }
File.write(dest+".json",JSON.pretty_generate({result:,verified:false,sources:,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["closed four callback entries, no direct external calls, stable binding and guard receiver for multi-ID lookup",
    "standard AR where, or, preload, ids and each, typed associations, ordinary constructors",
    "only indexed writes or nil, stable before/after order and no intervening alias, helper or action mutation of inputs"]}))
