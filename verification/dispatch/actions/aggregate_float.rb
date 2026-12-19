require_relative "cache_store_paths"
root,prior,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
Dir.glob("app/**/*.rb",base:root).each do |path|
  src=File.read("#{root}/#{path}")
  next unless src.include?(".to_f")
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    defs=cl.body&.body&.grep(Prism::DefNode) || []
    defs.reject(&:receiver).each do |fn|
      match=/\A(\w+)\[:(\w+)\]\.to_f\z/.match(fn.body&.slice.to_s)
      next unless match
      _,producer,col=match.to_a
      key=["::"+cl.constant_path.slice,false,fn.name.to_s]
      next unless table.dig(key,"result")==false
      sources=defs.select { !_1.receiver && _1.name.to_s==producer }
      next unless sources.one?
      fetch=sources.first.body&.body&.then { _1.first if _1.one? }
      next unless Prism::CallNode===fetch && fetch.name==:fetch && fetch.receiver.slice=="Rails.cache"
      next unless Prism::BlockNode===fetch.block && fetch.block.body.body.one?
      expr=fetch.block.body.body.first
      next unless expr.slice.end_with?(".first.symbolize_keys!")
      query=expr.receiver.receiver
      next unless Prism::CallNode===query && query.name==:exec_query && query.receiver.slice=="ActiveRecord::Base.connection"
      sql=query.arguments.arguments.first
      next unless Prism::StringNode===sql
      projection=sql.unescaped.split(/\bfrom\b/i,2).first
      next unless projection.scan(/\bas\s+#{col}\b/i).one?
      agg=projection[/\b(avg|stddev|sum)\(\w+\)\s+as\s+#{col}\b/i,1]
      next unless agg
      plans << {change:[key,nil,"::Float"],path:,sha:Digest::SHA256.hexdigest(src),
        lines:[fn.location.start_line,query.location.start_line],producer:,col:,agg:,
        ids:["dispatch:"+key.first+"#"+producer,"cache","sql:"+agg,"keys","Hash#[]","NilClass#to_f","Integer#to_f","Float#to_f","BigDecimal#to_f","String#to_f"]}
    end
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,boot:data["boot"],verified:false,rename:false,
  assumptions:["ordinary dispatch including subclasses and no local shadowing","validated SQL projection and symbol keys; cache hits obey same row schema as misses","adapter returns nil, Integer, Float, BigDecimal or String; standard conversions on normal return"]}))
p changes
