require_relative "forward_exit"

def aggregate(body,facts)
  cache=body.body.last
  return unless body.body.one? && Prism::CallNode===cache && cache.name==:fetch && cache.receiver.slice=="Rails.cache" &&
    Prism::BlockNode===cache.block && cache.block.body.body.size==2
  rank,iter=cache.block.body.body
  return unless Prism::LocalVariableWriteNode===rank && rank.value.slice=="0"
  return unless iter.name==:each_with_object && iter.arguments.slice=="{}" && iter.block.body.body.one?
  obj,hash=iter.block.parameters.parameters.requireds.map { _1.name.to_s }
  write=iter.block.body.body.first
  return unless write.name==:[]= && write.receiver.slice==hash && write.arguments.arguments.first.slice=="#{obj}.id"
  pairs=write.arguments.arguments.last
  return unless Prism::HashNode===pairs && all(iter.block,Prism::BreakNode).empty? && all(cache,Prism::ReturnNode).empty?
  cursor=iter.receiver
  chain=[]
  while Prism::CallNode===cursor
    chain.unshift(cursor)
    cursor=cursor.receiver
  end
  return unless Prism::ConstantReadNode===cursor
  model=facts["models"].find { _1["name"]==cursor.slice } or return
  return unless model["scopes"].include?(chain.first.name.to_s) && chain.drop(1).map(&:name)==%i[joins where group select having order limit]
  attr=model["attributes"].to_h { [_1["name"],_1] }
  return unless attr.dig("id","reads")=="::Integer" && attr.dig("id","null")==false
  relation=model["associations"].find { |a| ":"+a["name"]==chain[1].arguments.slice } or return
  joined=facts["models"].find { _1["name"]==relation["model"] } or return
  flags=joined["attributes"].find { _1["name"]=="flags" && _1["reads"]=="::Integer" } or return
  sql=all(chain[4].arguments,Prism::StringNode).first&.unescaped&.downcase or return
  return unless sql.strip.start_with?("#{model["table"]}.id,") && sql.include?("sum(flags)")
  aliases=sql.scan(/\bas\s+(\w+)/).flatten
  fields=pairs.elements.map do |pair|
    return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
    v=pair.value
    name=pair.key.unescaped
    type=if v.slice=="#{rank.name} += 1" || Prism::IntegerNode===v
      "::Integer"
    elsif v.slice=="#{obj}.#{name}"
      if attr[name]
        return unless attr[name]["reads"]=="::String" && sql.include?("#{model["table"]}.#{name}")
        "::String?"
      elsif aliases.include?(name)
        # Numeric SQL aliases only. No dynamic evaluation of the SQL text.
        return unless %w[sigma n_comments n_stories n_flags average_flags percent_flagged].include?(name)
        "::Numeric?"
      end
    end
    return unless type
    "#{name}: #{type}"
  end
  return unless fields.size==9
  ["::Hash[::Integer, { #{fields.join(', ')} }]",{key:cache.arguments.arguments.first.slice,
    model:model["name"],flags:,aliases:,fields:,sql:,write:write.location.start_offset}]
end

root,saved,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
FileUtils.cp_r(prior,dest)
deps={}
read=lambda do |path|
  src=File.binread("#{root}/#{path}")
  deps[path]=Digest::SHA256.hexdigest(src)
  raise unless deps[path]==facts.dig("inputs","files",path)
  Prism.parse(src).value
end
tree=read.call("app/controllers/mod/flagged_controller.rb")
action=all(tree,Prism::DefNode).find { _1.name==:commenters }
assignment=action.body.body.last
call=assignment.value
raise unless Prism::InstanceVariableWriteNode===assignment && Prism::LocalVariableReadNode===call.receiver
writes=all(action,Prism::LocalVariableWriteNode).select { _1.name==call.receiver.name }
raise unless writes.one? && writes.first.value.receiver.slice=="FlaggedCommenters" && writes.first.value.name==:new
producer=all(read.call("app/models/flagged_commenters.rb"),Prism::DefNode).find { _1.name==call.name }
type,proof=aggregate(producer.body,facts)
raise unless type
apply=ENV["CACHE"]=="shape"
if apply
  path="#{dest}/mod/flagged_controller.rbs"
  text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/mod/flagged_controller.rbs")
  raise unless text.sub!(/^(  def #{action.name}: .* -> )untyped$/) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
p [type,apply]
File.write(dest+".json",JSON.pretty_generate({deps:,proof:,apply:,type:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["normal SQL only: integer primary key, numeric or null aggregate expressions and unchanged adapter decoding",
    "first aggregates call may raise; no claim of database support for stddev or if",
    "all cache hits including old writers and serializer preserve symbol-keyed record shape; no hidden mutations",
    "ordinary constructor, scope and alias readers; each_with_object returns accumulator"]}))
