require_relative "query_exits"
require_relative "association_guard"

root,symbols,boot,out=ARGV
calls=JSON.parse(File.read(symbols))
raise unless calls["boot"]==Digest::SHA256.file(boot).hexdigest
facts=JSON.parse(File.read(boot))
controllers=facts["controllers"].to_h { [_1["name"],_1] }
plans=calls["implicit"].filter_map do |r|
  next unless r["host"]=="index_by" && r["holds"].empty? && r["edge"]["hold"].empty? && r["attribute"]
  next unless r["edge"]["candidates"]==["::Enumerable#index_by"] && r["edge"]["original"]=="untyped"
  src=File.read("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    controller=controllers["::"+cl.constant_path.slice]
    next unless controller
    cl.body.body.grep(Prism::DefNode).each do |fn|
      next unless !fn.receiver && Prism::StatementsNode===fn.body
      fn.body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
        c=write.value
        next unless (Prism::CallNode===c && c.name==:index_by && !c.safe_navigation?)
        next unless Prism::BlockArgumentNode===c.block && AssociationGuard.span(c.block.expression)==r["span"]
        q=QueryExits.new(root,facts,controller,fn)
        type=q.indexed(c)&.first&.type
        next unless type && type=="::Hash[::Integer?, #{r["candidate"].first}]"
        ids=r["deps"]+["callbacks:"+controller["name"],"memo invariant","Enumerable#index_by"]
        next if ids.include?(ENV["REVOKE"])
        r=r.merge(write:write.name,action:[controller["name"],fn.name],type:,ids:,trace:q.trace)
      end
    end
  end
  r if r.key?(:write)
end
File.write(out,JSON.pretty_generate({plans:,boot:calls["boot"],verified:false,rename:false,
  assumptions:["standard authentication callback and same-model memo across both paths",
    "ordinary public id and Symbol#to_proc, one element per yield, write point only"]}))
p plans.map { _1.values_at(:action,:type) }
