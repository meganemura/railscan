# frozen_string_literal: true
require_relative "aligned_exit"

module RenderClassFlow
  module_function
  def partial(src,models)
    tags = src.scan(/<%(=?)(.*?)%>/m)
    return if tags.empty? || tags.size!=src.scan("<%").size || tags.size!=src.scan("%>").size
    return unless tags.size.even?
    entries = tags.each_slice(2).map do |(prefix,call),(close,tail)|
      return unless prefix=="=" && close.empty? && tail.strip=="end"
      m = call.strip.match(/\A(\w+) (\w+), ([A-Z]\w*) do\z/)
      return unless m && models.include?(m[3])
      m.captures
    end
    return unless entries.map { _1.take(2) }.uniq.one?
    [*entries.first.take(2),entries.map(&:last)]
  end

  def callback(tree,name,slot,action)
    methods = tree.body.body.grep(Prism::DefNode).reject(&:receiver)
    before = methods.select { _1.name.to_s==name }
    targets = methods.select { _1.name.to_s==action }
    return unless before.one? && targets.one? && Prism::StatementsNode === before.first.body && before.first.body.body.one?
    write = before.first.body.body.first
    return unless Prism::InstanceVariableWriteNode === write && write.name.to_s==slot &&
      Prism::CallNode === write.value && write.value.name==:find && !write.value.safe_navigation?
    return if targets.first.breadth_first_search { |n| n.type.to_s.start_with?("instance_variable_") &&
      n.type!=:instance_variable_read_node && n.name.to_s==slot }
    write.location.start_offset
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,route,boot,controller,view,part,rel,out = ARGV
  d = JSON.parse(File.read(ledger))
  routes = JSON.parse(File.read(route))
  raise unless Digest::SHA256.file(boot).hexdigest==d["boot"] && routes["boot"]==d["boot"] &&
    d["sources"]["config/routes.rb"]==routes["routes"]
  models = JSON.parse(File.read(boot)).fetch("models").map { _1.fetch("name") }
  texts = d["sources"].to_h do |p,h|
    s = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  name,local,kinds = RenderClassFlow.partial(texts.fetch(part),models)
  raise unless name
  path = part.delete_prefix("app/views/").delete_suffix(".html.erb").sub(%r{/_},"/")
  refs = texts.select { |_,s| s.include?(path) }
  raise unless refs.keys==[view] && refs.values.first.scan(path).one?
  slot = refs.values.first[/<%=\s*render "#{Regexp.escape(path)}", #{local}: (@\w+)\s*%>/,1] or raise
  raise if refs.values.first.match?(/#{slot}\s*[|&+]*=(?!=)/)
  tree = Prism.parse(texts.fetch(controller))
  raise unless tree.success?
  cls = tree.value.statements.body.first
  action = File.basename(view,".html.erb")
  rows = routes["rows"].select { _1["key"].first==cls.constant_path.slice && _1.dig("route","action")==action }
  raise unless rows.one?
  r = rows.first
  raise unless r["source"]==d["sources"][controller] && r["context"]&.match?(/\A::\w+\z/) && r["declared"]
  at = RenderClassFlow.callback(cls,r["key"].last,slot,action) or raise
  row = d["evidence"].find { _1["key"].last==name && _1.dig("origin","sites") } or raise
  raise unless texts.values.sum { _1.scan(/\b#{name}\b/).size }==kinds.size+1
  sig = File.read(File.join(dir,rel))
  old = row["after"]
  raise unless sig.lines.count(old+"\n")==1
  args = old.match(/\(untyped (\w+), untyped (\w+), \*\*untyped\)/) or raise
  union = kinds.uniq.sort.map { "singleton(::#{_1})" }.join(" | ")
  fresh = old.sub("untyped #{args[2]},","(#{union}) #{args[2]},")
  fresh = fresh.sub("untyped #{args[1]},","#{r["context"]} #{args[1]},") unless ENV["HOLD_ROUTE"]
  row["after"] = fresh
  row["origin"]["render_flow"] = {controller:,view:,part:,at:,slot:,route:r,route_contract:routes["assumes"],
    kinds:,local:,hold_route:!!ENV["HOLD_ROUTE"],assumes:"closed ordinary ERB render sites, path precedence and callback order, unchanged view assigns, model constant lookup and partial locals. Revoke on alternate render, rebinding, extra caller or path mutation. General find remains array-capable."}
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  File.write(File.join(out,rel),sig.sub(old,fresh))
  File.write(out+".json",JSON.generate(d))
  puts fresh
end
