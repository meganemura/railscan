# frozen_string_literal: true
require_relative "guard_map_read"
src = <<~CODE
  module A
    def run(x: {})
      if changed(x); yes(x); else; no(x); end
    end
    def changed(y)
      compare(y) && ready
    end
    def compare(z)
      z.select { |k,v| item.attributes[k.to_s] != v }.present?
    end
  end
CODE
def check(src)
  q = [Prism.parse(src).value]
  q.each { q.concat(_1.compact_child_nodes) }
  pairs = q.grep(Prism::CallNode).map do |n|
    row = {"kind"=>"typed","method_decls"=>["::A##{n.name}"]}
    [[n.location.start_offset,n.location.end_offset,n.name.to_s],row,row.dup]
  end
  GuardMapRead.inspect_path(src,"run","x",pairs)
end
raise unless check(src).map { _1[:param] } == %w[y z]
raise if check(src.sub("select","select!"))
raise if check(src.sub("item.attributes","z.clear; item.attributes"))
raise if check(src.sub("compare(y)","compare(y.clear)"))
raise if check(src.sub("!= v","!= v.replace(k)"))
raise if check(src.sub("&& ready","&& ready(y)"))
