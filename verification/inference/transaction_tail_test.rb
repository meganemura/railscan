# frozen_string_literal: true
require_relative "transaction_tail"
src = <<~CODE
  module M
    def pick(x)
      if ready
        a(x)
      else
        b(x)
      end
    end
    def a(x)
      transaction { prepare(x); update!(x) }
    end
    def b(x)
      transaction { update!(x) }
    end
  end
CODE
def check(src,decl="::ActiveRecord::Transactions#transaction")
  q = [Prism.parse(src).value]
  q.each { q.concat(_1.compact_child_nodes) }
  pairs = q.grep(Prism::CallNode).map do |n|
    target = n.name==:transaction ? decl : "::M##{n.name}"
    r = {"kind"=>"typed","method_decls"=>[target],"return_type"=>n.name==:update! ? "true" : "untyped"}
    [[n.location.start_offset,n.location.end_offset,n.name.to_s],r,r.dup]
  end
  TransactionTail.derive(src,pairs).last.keys
end
raise unless check(src) == %w[a b pick]
raise unless check(src,"::M#transaction").empty?
raise unless check(src.sub("prepare(x)","return false if x")) == ["b"]
raise unless check(src.sub("prepare(x)","prepare { return false }")) == ["b"]
raise unless check(src.sub("update!(x)","update!(x); false")) == ["b"]
raise unless check(src.sub("b(x)","unknown(x)")) == %w[a b]
