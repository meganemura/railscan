require_relative "forward_catalog"
require "prism"
app,base,api,out = ARGV
rows = JSON.parse(pin("#{base}/view.json","c990d5b9aad4fbce64137afc6ed4812f6516b79291bd5cb783b458a8d96836fc"))
sha = "637da821b24ef00bd8f222238ddaf984d267c1a19443e5daa99dfe9473e26f6c"
pin("#{api}/capture.rb",sha)
sources = {}
sites = []
Dir.glob("app/**/*.{erb,rb}",base:app).sort.each do |path|
  src = File.read("#{app}/#{path}")
  sources[path] = Digest::SHA256.hexdigest(src)
  src.each_line.with_index(1) do |line,no|
    next unless line.match?(/\bcontent_for\b/)
    raise path unless path.end_with?(".erb") && line.scan(/\bcontent_for\b/).one?
    expr = line.match(/<%=?\s*(content_for\b[^\n]*?)\s*%>/)[1]
    code = expr.end_with?(" do") ? expr+"; end" : expr
    tree = Prism.parse(code)
    raise code unless tree.success? && tree.value.statements.body.one?
    call = tree.value.statements.body.first
    call = call.left if Prism::OrNode===call
    raise code unless Prism::CallNode===call && !call.receiver && call.name==:content_for &&
      call.arguments.arguments.one? && Prism::SymbolNode===call.arguments.arguments.first &&
      (!call.block || Prism::BlockNode===call.block)
    key = call.arguments.arguments.first.unescaped
    raise key unless key.match?(/\A[a-z_]+\z/)
    sites << [path,no,key,!!call.block]
  end
end
raise unless sites.size==67 && sites.count(&:last)==66
Dir.mkdir(out)
File.write("#{out}/sites.json",JSON.generate({sources:,sites:}))
keys = sites.map{|s|s[2]}.uniq.sort
file = "#{out}/keys.json"
File.write(file,JSON.generate([keys,sites.map{|s|s[2]}]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/ContentFlow.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*keys.size
pending = rows.select{|r|r["method"]=="content_for"}.to_h{|r|[r["iface"],r]}
raise unless pending.size==15
FileUtils.cp_r("#{base}/sig",out)
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  bytes = File.read(path)
  edits = []
  RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
    r = pending.delete(d.name.to_s)
    next unless r
    m = d.members.find{|node|node.name==:content_for}
    raise unless r["sha"]==sha && r["active"].any? && r["active"].all? && branches(m)==[r["provider"]]
    target = r["provider"].sub("untyped name","("+keys.map{|k|":"+k}.join(" | ")+") name")
    parsed = RBS::Parser.parse_method_type(target)
    raise unless parsed.type.required_positionals.fetch(0).type.types.map(&:literal)==keys.map(&:to_sym)
    r["provider"] = parsed.to_s
    r["requires"] = [r["requires"],"only sites.json calls, stable key identity, nested capture preserves buffer invariant"]
    loc = m.overloads.first.method_type.location
    edits << [loc.start_pos,loc.end_pos,target]
  end
  edits.sort.reverse_each{|a,z,t|bytes[a...z]=t}
  File.write(path,bytes) unless edits.empty?
end
raise unless pending.empty?
File.write("#{out}/view.json",JSON.generate(rows))
p [sources.size,sites.size,keys]
