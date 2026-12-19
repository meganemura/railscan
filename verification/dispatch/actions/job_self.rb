require_relative "cache_store_paths"
root,prior,index,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==data["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
empty=table.values.reject { _1["result"] || _1["params"].values.any? }
p empty.map { _1["reason"].to_s[0,25] }.tally
plans=[]
ledger["rows"].select { %w[perform_now perform_later].include?(_1["site"].last) }.group_by { _1["receiver"] }.each do |recv,rows|
  owner=recv.to_s[/\Asingleton\((::\w+)\)\z/,1]
  key=[owner,false,"perform"]
  dest=table[key]
  next unless dest && dest["reason"].to_s.start_with?("it overrides ActiveJob") && dest["params"].size==1
  origins=rows.map do |row|
    path,sha,pos,stop,selector=row["site"]
    next unless selector=="perform_later" && row["candidates"]==["::ActiveJob::Enqueuing::ClassMethods#perform_later"]
    src=File.read("#{root}/#{path}")
    raise unless Digest::SHA256.hexdigest(src)==sha
    tree=Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).flat_map do |cl|
      cl.body.body.grep(Prism::DefNode).filter_map do |fn|
        next if fn.receiver
        call=fn.body&.body&.last
        call=call.statements.body.first if Prism::IfNode===call && call.statements.body.one?
        next unless call&.slice=="#{owner.delete_prefix('::')}.perform_later(self)"
        loc=call.location
        next unless [loc.start_line,loc.start_column,loc.end_line,loc.end_column]==[pos["line"],pos["column"],stop["line"],stop["column"]]
        {site:row["site"],caller:fn.name,type:"::"+cl.constant_path.slice,targets:row["candidates"]}
      end
    end.then { _1.first if _1.one? }
  end
  next unless origins.all?
  types=origins.map { _1[:type] }.uniq
  next unless types.one?
  plans << {change:[key,dest["params"].keys.first,types.first],origins:,ids:["GlobalID","perform_later",owner+":entries",owner+":callbacks"]}
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,boot:data["boot"],verified:false,rename:false,
  assumptions:["all entries are the listed direct model sends; exclude old queued payloads, dynamic dispatch, external calls and untyped job receivers only by explicit premise","ordinary instance self, stable perform dispatch, unchanged callback arguments and successful GlobalID restoration preserving model type; conditional entry projection only, not a replacement superclass contract"]}))
p changes
