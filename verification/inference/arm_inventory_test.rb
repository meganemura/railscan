# frozen_string_literal: true
require_relative "arm_inventory"
p1 = {"boot"=>"a","delta"=>[{"key"=>["::A",false,"m","return"],"now"=>[true,"::Money?"],"kind"=>"gain"}]}
l = {"boot"=>"a","evidence"=>[{"key"=>["A","instance","m"],"boot"=>"a","origin"=>{"writes"=>[1]}}]}
rows = ArmInventory.rows(p1,l)
raise unless ArmInventory.rows(p1,l,rows).first.last == "same_text"
rows.first[6] = "::Money"
raise unless ArmInventory.rows(p1,l,rows).first.last == "review"
l["evidence"].first["origin"]["writes"] << 2
newrow = ArmInventory.rows(p1,l).first
raise unless newrow[4] == rows.first[4] && newrow[5] != rows.first[5]
begin
  ArmInventory.rows(p1,l,rows+rows)
  raise "accepted"
rescue RuntimeError => e
  raise unless e.message == "ambiguous peer"
end
