require_relative "association_guard"

module TransactionExit
  extend self
  TARGETS=%w[::ActiveRecord::Transactions#transaction ::ActiveRecord::Transactions::ClassMethods#transaction].freeze

  def shape(fn,allow_symbol:false)
    return unless Prism::StatementsNode===fn.body
    tail=fn.body.body.last
    guard=Prism::IfNode===tail || Prism::UnlessNode===tail
    if guard
      return if tail.compact_child_nodes.size!=2 || !tail.statements
      tail=tail.statements.body.last
    end
    return unless Prism::CallNode===tail && tail.name==:transaction && !tail.safe_navigation? && Prism::BlockNode===tail.block &&
      !tail.arguments && Prism::StatementsNode===tail.block.body
    return if fn.breadth_first_search { |n| Prism::ReturnNode===n }
    return if tail.block.breadth_first_search { |n| Prism::NextNode===n || Prism::BreakNode===n || Prism::RedoNode===n }
    last=tail.block.body.body.last
    return unless Prism::CallNode===last && (!last.block || (allow_symbol && Prism::BlockArgumentNode===last.block)) && !last.safe_navigation?
    [tail,last,guard]
  end

  def lookup(index,node)
    l=node.location
    e=node.block ? node.message_loc : l
    rows=index[[l.start_line,l.start_column,e.end_line,e.end_column,node.name.to_s]]
    return unless rows&.size==1 && rows.first["hold"].empty? && rows.first["candidates"].size==1
    rows.first
  end

  def classify(owner,single,node,row)
    candidate=row["candidates"].first
    case node.name
    when :destroy!
      return owner if !single && !node.receiver && !node.arguments && candidate=="::ActiveRecord::Persistence#destroy!"
    when :save!
      return "true" if !single && !node.receiver && !node.arguments && candidate==owner+"#save!" && row["original"]=="true"
    when :create!
      args=node.arguments&.arguments
      return unless args&.size==1 && [Prism::HashNode,Prism::KeywordHashNode].include?(args.first.class)
      return unless Prism::ConstantReadNode===node.receiver
      model="::"+node.receiver.slice
      return model if candidate==model+".create!" && row["original"]==model
    end
    nil
  end

  def plans(root,ledger,table)
    out=[]
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      next unless rows.any? { _1["site"].last=="transaction" }
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      parsed=Prism.parse(src)
      raise path unless parsed.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      parsed.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        owner="::"+cl.constant_path.slice
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !(Prism::SelfNode===fn.receiver)
          single=!!fn.receiver
          key=[owner,single,fn.name.to_s]
          next unless table[key] && !table[key]["result"]
          tx,last,guard=shape(fn)
          next unless tx
          send=lookup(index,tx)
          exit_row=lookup(index,last)
          next unless send && TARGETS.include?(send["candidates"].first) && exit_row
          normal=classify(owner,single,last,exit_row)
          next unless normal
          ids=[send["candidates"].first,exit_row["candidates"].first,"source:"+path,"body:"+key.join("/")]
          out << {key:,path:,sha:,send:,exit_row:,ids:,normal:,rollback:"nil",guard_nil:guard,
            exceptional:"propagate",type:normal+"?",active:!ids.include?(ENV["REVOKE"])}
        end
      end
    end
    out
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=TransactionExit.plans(root,ledger,table)
  edits=plans.select { _1[:active] }.map { [_1[:key],nil,_1[:type]] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["same indexed source, class definitions, lexical constants, lookup and receiver hierarchy including subclasses",
      "transaction returns yielded value or nil on swallowed rollback; other raised exceptions do not return",
      "standard Rails destroy! returns self, save! true, create! with one hash returns model; no nonlocal control injection"]}))
  p edits
end
