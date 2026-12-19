# frozen_string_literal: true
require "digest"
require "rbs"
require "json"

# Independent fixture expectations. The writer may not select its
# own proof scope or silently switch the subject under the verifier.
module PredicateInput
  module_function
  FILES = {
    "Gemfile.lock"=>"7ce7748eb725e022760a825101e6d96eca2aa9a5c46a7802fd8707a72cc1f351",
    "config/sigfactory.rb"=>"99ea0bade26f057fac0337de86945bdb376c68215951e327a19e11b5068c4cc6",
    "app/services/delivery_status.rb"=>"4fe78702d2b39fbedd4b3d3c34b9786f0182a15d18666fd080c2e5551f62be75",
    "vendor/tracking/records.rb"=>"951f02c425f3d025bd3711ae097805d3bd8b002bb3321c5b0e2410b30290adc8",
    "sig/sigfactory/delivery_status.rbs"=>"dece8eb16ff081113788edb425d1cbb85762838fb81105f805c34c70d552df3a",
    "conditional/delivery_status.rbs"=>"118552862aa4b884098106b2da811f094a3f6194b9ef7d223f9883195a4e85e3"
  }.freeze
  BODIES = {
    "caller"=>["app/services/delivery_status.rb","def self.delivered?(number) = Tracking::Shipment.find_by!(number: number).delivered?"],
    "callee"=>["vendor/tracking/records.rb",'def delivered? = scans.exists?(place: "door")']
  }.freeze

  def bound(files,proof)
    return false unless FILES.all? { |path,sha| Digest::SHA256.hexdigest(files.fetch(path)) == sha }
    return false unless proof.fetch_values("owner","name","model","association","target","accepted","open","conditional") ==
      ["DeliveryStatus","delivered?","Tracking::Shipment","scans","Tracking::Scan",false,"untyped","bool"]
    BODIES.all? do |role,(path,body)|
      row = proof.fetch(role)
      src = files.fetch(path)
      i = src.index(body)
      i && i == src.rindex(body) && row.fetch_values("file","sha","span","line") ==
        [path,FILES.fetch(path),[i,i+body.bytesize],src.byteslice(0,i).count("\n")+1]
    end
  end

  def member(text)
    _,_,decls = RBS::Parser.parse_signature(text)
    raise unless decls.one? && decls.first.name.to_s == "::DeliveryStatus"
    m = decls.first.members.select { _1.name == :delivered? }
    raise unless m.one? && m.first.kind == :singleton
    m.first.location.source
  end
end

root = ARGV.fetch(0)
files = PredicateInput::FILES.keys.to_h { [_1,File.binread(File.join(root,_1))] }
proof = JSON.parse(File.read("#{root}/conditional/proof.json"))
raise unless PredicateInput.bound(files,proof)
files.each { |path,s| raise if PredicateInput.bound(files.merge(path=>s+" "),proof) }
raise if PredicateInput.bound(files,proof.merge("accepted"=>true))
raise if PredicateInput.bound(files,proof.merge("callee"=>proof["caller"]))
names = proof.fetch("required")
raise unless names.size == 13 && names.all? { _1.match?(/\A[a-z_]+\z/) }
raise unless names.to_h { [_1,"untyped"] } == proof.fetch("withdrawn")
a,b = PredicateInput::FILES.keys.last(2).map { PredicateInput.member(files.fetch(_1)) }
puts <<~LEAN
  import Predicate
  open AppRBS.Shop AppRBS.Predicate
  def facts : List String := #{names.inspect}
  def before : List Member := [⟨"::DeliveryStatus",#{a.dump}⟩]
  def after : List Member := [⟨"::DeliveryStatus",#{b.dump}⟩]
  example : facts = required := by decide +kernel
  example : binds (delivery "delivered?") before "untyped" ∧
    candidate (delivery "delivered?") after facts ∧
    candidate (delivery "delivered?") after [] = false := by decide +kernel
  example : ∀ v, Exec facts v → ∃ b, v = Value.boolean b :=
    fun _ e => (sound (h := delivery "delivered?") (rows := after) (by decide +kernel) e).2
LEAN
names.each do |n|
  puts "example : Exec (facts.erase #{n.dump}) .foreign := counter (by decide +kernel)"
end
