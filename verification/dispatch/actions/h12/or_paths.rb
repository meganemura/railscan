require "prism"
require "json"
require "digest"
file,root,out=ARGV
data=JSON.parse(File.read(file))
data["rows"].group_by{|r|r["path"]}.each do |path,rows|
  src=File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==data["pins"].fetch(path)
  Prism.parse(src).value.breadth_first_search do |n|
    if Prism::OrNode===n && (m=/\Aparams\[:(\w+)\] \|\| params\[:(\w+)\]\z/.match(n.slice))
      lhs,rhs=m.captures
      left,right=[n.left,n.right].map do |node|
        rows.find{|r|r["pos"]=={"line"=>node.location.start_line,"column"=>node.location.start_column}}
      end
      if left && right && left["key"]==lhs && right["key"]==rhs
        incoming=right["hosts"] ? right["hosts"].flat_map{|h|h["incoming"]} : right["entries"]
        yes,no=incoming.partition{|e|e.last.include?(lhs)}
        right["or_split"]={lhs:,rhs:,excluded:yes,remaining:no}
        if no.any? && no.all?{|e|e.last.include?(rhs)} && yes.any?
          right["entries"]=no
          right["status"]="required"
          right["deps"]=Array(right["deps"])+%w[truthy_path or_semantics complete_host_graph no_unknown_override closed_callbacks no_unlisted_sends]
        end
        p [path,yes.size,no.size,right["status"]]
      end
    end
    false
  end
end
File.write(out,JSON.pretty_generate(data))
