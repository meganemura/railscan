require_relative "transaction_exit"
def shape(src)
  parsed=Prism.parse("def f; #{src}; end")
  raise unless parsed.success?
  TransactionExit.shape(parsed.value.statements.body.first)
end
raise unless shape("transaction { save! }")
raise unless shape("transaction { save! } if ok").last
["return 1 if x; transaction { save! }","transaction { next :bad if x; save! }",
 "transaction { break 1 if x; save! }","if x; transaction { save! }; else; 1; end",
 "other { save! }"].each { raise _1 if shape(_1) }
row={"original"=>"::A","candidates"=>["::A.create!"]}
raise if TransactionExit.classify("::A",true,shape("transaction { A.create!([]) }")[1],row)
puts "transaction OK"
