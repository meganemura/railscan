require_relative "exits"
root,out = ARGV
rows = JSON.parse(File.read("#{out}/model-exits.json"))
pending = rows.map do |r|
  src = File.binread(File.join(root,r["path"]))
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  tree = Prism.parse(src).value
  defs = tree.statements.body.grep(Prism::ClassNode).select { "::#{_1.constant_path.slice}" == r["owner"] }
  raise unless defs.one?
  methods = defs.first.body.body.grep(Prism::DefNode).reject(&:receiver)
  n = methods.find { _1.name_loc.start_offset == r["byte"] }
  raise unless n.name.to_s == r["name"] && !Exits.new.result(n)[:type]
  calls = methods.filter_map do |m|
    hit = m.body&.breadth_first_search { Prism::CallNode === _1 && _1.name == n.name &&
      (!_1.receiver || Prism::SelfNode === _1.receiver) }
    [m.name,hit.location.start_offset] if hit
  end
  sites = r["plan"]["exits"].filter_map do |e|
    next unless e["needs"].any? { _1.start_with?("ActiveRecord/") }
    call = n.breadth_first_search { Prism::CallNode === _1 && _1.location.start_offset == e["offset"] }
    raise unless Prism::ConstantReadNode === call.receiver
    raise if call.name == :where && !call.arguments
    e["needs"].grep(/@/).each do |dep|
      file,sha,_ = dep.split("@")
      raise unless Digest::SHA256.file(file).hexdigest == sha
    end
    [call.receiver.slice,call.name,e["offset"],e["needs"]]
  end
  raise if sites.empty?
  r.slice("path","sha","byte","name","owner").merge(sites:,calls:,accepted:false,
    reason:"missing effective boot receiver, dispatch owner and generated signature digest")
end
p pending.map { [_1["byte"],_1[:sites].map { |s| s.take(3) },_1[:calls]] }
File.write("#{out}/pending.json",JSON.pretty_generate(pending))
