# frozen_string_literal: true
require_relative "peer_transfer"
old = "  def keep?: (untyped node) ?{ (?) -> untyped } -> untyped"
row = {"before"=>old,"after"=>old.sub("(untyped ","(::Node ")}
base = old.delete_suffix("untyped")+"bool"
sig,proof = PeerTransfer.transfer(base+"\n",row)
raise unless sig == base.sub("(untyped ","(::Node ")+"\n" && proof["before"]==base
[sig,base+"\n"+base,base.sub("bool","::String")].each do |bad|
  begin
    PeerTransfer.transfer(bad,row)
    raise "accepted"
  rescue RuntimeError => e
    raise unless %w[conflict ambiguous].include?(e.message)
  end
end
