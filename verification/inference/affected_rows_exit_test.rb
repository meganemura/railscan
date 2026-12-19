require_relative "affected_rows_exit"

def infer(src, decl="::ActiveRecord::Relation#delete_all", peer=decl, known={})
  tree = Prism.parse("def perform; #{src}; end")
  raise unless tree.success?
  fn = tree.value.statements.body.first
  call = fn.breadth_first_search { |n| Prism::CallNode === n && n.name==:delete_all }
  site = [call.location.start_offset,call.location.end_offset,"delete_all"]
  rows = [decl,peer].map { |d| {"kind"=>"typed","method_decls"=>Array(d),"return_type"=>"untyped"} }
  AffectedRowsExit.tail(fn,{site=>rows},known)&.first
end

src = "rows.delete_all"
raise unless infer(src)=="::Integer" && infer(src+" == 1")=="bool"
raise if infer("return nil if skip; "+src) || infer("rows&.delete_all") || infer(src+" == value")
raise if infer(src,"Other#delete_all") || infer(src,"ActiveRecord::Relation#delete_all","Other#delete_all")
raise if infer(src,%w[ActiveRecord::Relation#delete_all Other#delete_all])
raise unless infer(src,"Other#delete_all","Other#delete_all",{["Other","instance","delete_all"]=>"::Integer"})=="::Integer"

def tx_result(body, peer="::ActiveRecord::Transactions#transaction")
  tree = Prism.parse("def run; transaction do; #{body}; end; end")
  raise unless tree.success?
  fn = tree.value.statements.body.first
  pairs = {}
  fn.breadth_first_search do |n|
    if Prism::CallNode === n && [:transaction,:update_all].include?(n.name)
      key = [n.location.start_offset,n.location.end_offset,n.name.to_s]
      targets = n.name == :transaction ? ["::ActiveRecord::Transactions#transaction",peer] : ["::ActiveRecord::Relation#update_all"]*2
      pairs[key] = targets.map { |t| {"kind"=>"typed","method_decls"=>[t],"return_type"=>"untyped"} }
    end
    false
  end
  AffectedRowsExit.tail(fn,pairs,{})&.first
end

sql = "rows.update_all(active: false)"
raise unless tx_result(sql) == "(::Integer | nil)"
raise unless tx_result("if ready; #{sql}; end") == "(::Integer | nil)"
raise unless tx_result("#{sql} == 1") == "(bool | nil)"
raise if tx_result(sql,"Other#transaction") || tx_result("if ready; #{sql}; else; :other; end")
raise if tx_result("break :other if halted; #{sql}") || tx_result("next :other if skip; #{sql}")
