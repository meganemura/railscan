require_relative "exits"
require_relative "nonlocal"
root,out = ARGV
rows = JSON.parse(File.read("#{out}/report.json")).fetch("rows")
answers = rows.filter_map do |r|
  next unless !r["unsupported"] && r["reason"] == "nested control"
  source = File.binread(File.join(root,r["path"]))
  raise unless Digest::SHA256.hexdigest(source) == r["sha"]
  node = Prism.parse(source).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next unless node.breadth_first_search { Prism::CallNode === _1 && _1.name == :respond_to }
  plan = WithFormats.new.result(node)
  untrusted = WithFormats.new(off:[:respond_to]).result(node)
  raise if untrusted[:type]
  type = plan[:type]
  decl = "def #{node.name}: () ?{ (?) -> untyped } -> (#{type})" if type
  RBS::Parser.parse_signature("class Example\n  #{decl}\nend\n") if decl
  {site:r.values_at("path","sha","byte"),name:node.name,plan:,decl:,
    no_render:WithFormats.new(off:[:render]).result(node)[:type],no_selection:untrusted[:type],accepted:false}
end
p answers.map { _1.values_at(:name,:decl,:no_render,:no_selection) }
File.write("#{out}/nested.json",JSON.pretty_generate(answers))
