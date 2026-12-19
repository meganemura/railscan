require_relative "slots"

def check(b)
  raise "failed slot control" unless b
end

row = {"owner"=>"Box","singleton"=>false,"name"=>"pick","file"=>"app/models/b.rb","line"=>2,
       "sha"=>"digest","params"=>[["req","value"]],"sites"=>["s"],"ir"=>{"node"=>{"op"=>"nil","arg"=>"","xs"=>[]}}}
slot = row.slice("owner","singleton","name","file","line").merge("type"=>"::String","slot"=>"return")
def reasons(row,slot,cuts=[])
  Slots.join([row],[slot],cuts: cuts).first.fetch(:hold)
end
check(reasons(row,slot).empty?)
check(reasons(row,slot.merge("slot"=>"value")).empty?)
check(reasons(row,slot.merge("slot"=>"unknown")) == ["parameter"])
check(reasons(row,slot.merge("singleton"=>true)) == ["missing_body"])
check(reasons(row,slot.merge("source_sha"=>"other")) == ["source_hash"])
check(reasons(row,slot.merge("line"=>3)) == ["location"])
check(reasons(row,slot.merge("type"=>"Array[untyped]")) == ["untyped"])
check(reasons(row.except("ir"),slot) == ["unsupported"])
check(reasons(row,slot,["B-SEND"]) == ["withdrawn"])
check(reasons(row.merge("sites"=>[]),slot,["B-SEND"]).empty?)
check(Slots.join([row,row],[slot]).first[:hold] == ["ambiguous_body"])
check(Slots.join([row],[slot,slot]).all? { |item| item[:hold] == ["ambiguous_slot"] })
check(reasons(row.merge("name"=>"to_param"),slot.merge("name"=>"to_param")) == ["nullable_review"])
puts "13 slot controls passed"
require_relative "inventory"
check(reasons(row,slot.merge("type"=>"-")) == ["absent"])
check(reasons(row.merge("name"=>"initialize"),slot.merge("name"=>"initialize","type"=>"void")) == ["constructor_void"])
check(reasons(row,slot,["B-OWNER"]) == ["withdrawn"])
check(reasons(row,slot,["S-STAGE"]) == ["withdrawn"])
owners = []
Inventory.walk(Prism.parse("class Box; T = Data.define(:a) do; def pick = a; end; def pick = nil; end").value) do |_,owner,_|
  owners << owner
end
check(owners == ["Box::T","Box"])
puts "5 owner, constructor and stage withdrawal controls passed"
