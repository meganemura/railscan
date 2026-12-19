require_relative "branch_ledger"
source = <<~SRC
  class Contact
    def name=(input)
      self.contact_id = nil
      if (candidate = Directory.find_by(label: input))
        self.contact_id = candidate.id
        @name = input
      else
        "例"; errors.add(:name, "unknown")
      end
    end
  end
SRC
path = "app/models/contact.rb"
sha = Digest::SHA256.hexdigest(source)
line = source.lines[7].chomp
a = line.b.index("errors.add")
b = line.bytesize
target = "::ActiveModel::Errors#add"
hit = {"site"=>[path,sha,{"line"=>8,"column"=>a},{"line"=>8,"column"=>b},"add"],
  "candidates"=>[target],"dependencies"=>["body:#{target}","receiver:errors"],"hold"=>[]}
ledger = {"boot"=>"b1","rows"=>[hit]}
entry = {"active"=>true,"id"=>"normal-add","signatures"=>["(untyped, untyped) -> ::ActiveModel::Error"]}
contracts = {"boot"=>"b1","methods"=>{target=>entry}}
solve = ->(src=source,events=[]) { BranchLedger.derive(src,path,"b1",ledger,contracts,revoke:events) }
row = solve.call.fetch(0)
raise unless row[:signature] == "[Input] (Input input) -> (Input | ::ActiveModel::Error)"
row[:dependencies].each { raise if solve.call(source,[_1]).any? }
raise if solve.call(source+"\n").any?
ledger["rows"] << hit.dup
raise if solve.call.any?
ledger["rows"].pop
hit["site"][2]["column"] -= 2
raise if solve.call.any?
hit["site"][2]["column"] += 2
hit["candidates"] << "::Other#add"
raise if solve.call.any?
hit["candidates"].pop
hit["hold"] << "open"
raise if solve.call.any?
hit["hold"].clear
contracts["boot"]="b2"
raise if solve.call.any?
contracts["boot"]="b1"
entry["signatures"] << "() -> nil"
raise if solve.call.any?
entry["signatures"].pop
raise unless solve.call.one?
entry["signatures"] = ["(::String, ::String) -> ::ActiveModel::Error"]
raise if solve.call.any?
