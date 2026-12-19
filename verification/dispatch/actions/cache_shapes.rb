require_relative "cache_store_paths"
root,prior,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
scalar="(::Integer | ::Float | ::BigDecimal | ::String)?"
table.each do |key,r|
  next if r["result"] || !r["reason"].to_s.include?("result of `cache`")
  owner,single,name=key
  path=r["reason"][/the def at (app\/[^:]+):/,1]
  next unless path
  src=File.read("#{root}/#{path}")
  cl=Prism.parse(src).value.statements.body.grep(Prism::ClassNode).find { "::"+_1.constant_path.slice==owner }
  next unless cl
  defs=cl.body.body.grep(Prism::DefNode)
  fn=defs.find { _1.name.to_s==name && !!_1.receiver==single }
  next unless fn && fn.body.body.one?
  fetch=fn.body.body.first
  next unless Prism::CallNode===fetch && fetch.receiver&.slice=="Rails.cache" && fetch.name==:fetch
  body=fetch.block.body
  last=body.body.last
  ids=["Rails.cache.fetch","cache:"+fetch.arguments.arguments.first.slice,"dispatch:"+key.join("/")]
  add=lambda do |dest,type,deps|
    plans << {change:[dest,nil,type],path:,sha:Digest::SHA256.hexdigest(src),line:fn.location.start_line,miss:last.slice,ids:deps}
  end
  case last.slice
  when /\.first\.symbolize_keys!\z/
    query=last.receiver.receiver
    next unless query.name==:exec_query && Prism::StringNode===query.arguments.arguments.first
    projection=query.arguments.arguments.first.unescaped.split(/\bfrom\b/i).first.strip.sub(/\Aselect\s+/i,"")
    cols=projection.split(",").map { /\A(?:avg|stddev|sum|count)\([\w*]+\) as (\w+)\z/.match(_1.strip)&.[](1) }
    next unless cols.all? && cols.uniq==cols
    add.call(key,"{ "+cols.map { "#{_1}: #{scalar}" }.join(", ")+" }",ids+["SQL.scalar","symbolize_keys!"])
  when /\.each_with_object\(\{\}\)/
    next unless last.name==:each_with_object && last.block.body.body.one?
    assign=last.block.body.body.first
    next unless assign.slice.start_with?("hash[u.id] = {") && last.block.parameters.slice=="|u, hash|"
    fields=assign.arguments.arguments.last.elements.map do |pair|
      k=pair.key.unescaped
      v=pair.value.slice
      t=case v
      when "rank += 1","0" then "::Integer"
      when "u.username" then "::String?"
      when "u."+k then "::Numeric?" if %w[sigma n_comments n_stories n_flags average_flags percent_flagged].include?(k) && last.receiver.slice.match?(/\bas #{Regexp.escape(k)}\b/)
      end
      "#{k}: #{t}" if t
    end
    next unless fields.all? && body.body.first.slice=="rank = 0" && last.slice.start_with?("User.active.")
    record="{ "+fields.join(", ")+" }"
    deps=ids+["aggregate_exit.numeric_aliases","SQL.scalar","User.id","User.username","Enumerable#each_with_object"]
    add.call(key,"::Hash[::Integer, #{record}]",deps)
    defs.each do |reader|
      dest=[owner,false,reader.name.to_s]
      next unless table.dig(dest,"result")==false && reader.body&.slice.to_s.match?(/\A#{name}\[\w+\.id\]\z/)
      add.call(dest,"(#{record})?",deps+["Hash#[]",reader.name.to_s])
    end
  when /\.zero\? \? 0\.0 : .*\.pick\(:(\w+)\) \* 0\.75\z/
    col=$1
    next unless File.read("#{prior}/#{File.basename(path,'.rb')}.rbs").include?("def #{col}: () -> ::Float")
    add.call(key,"::Float",ids+["typed pick:"+col,"Float#*","nil multiplication raises"])
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,boot:data["boot"],verified:false,rename:false,
  assumptions:["manual projection and alias review, ordinary dispatch, User primary key Integer, nullable username","stable cache schema including hits, no mutation, aggregate_exit numeric or null aliases in each_with_object; strings allowed only in raw exec_query","pick returns declared column or nil, standard multiplication, no early exits"]}))
p changes.map(&:first)
