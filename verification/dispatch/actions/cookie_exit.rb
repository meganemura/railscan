require_relative "forward_exit"

def jar_loop(fn)
  return unless Prism::StatementsNode===fn.body && fn.body.body.one?
  call=fn.body.body.first
  return unless Prism::CallNode===call && call.name==:each && call.receiver&.slice=="cookies" &&
    !call.safe_navigation? && !call.arguments && Prism::BlockNode===call.block
  return unless [Prism::ReturnNode,Prism::BreakNode,Prism::RedoNode].all? { all(call,_1).empty? }
  refs=all(fn,Prism::CallNode).select { _1.name==:cookies }
  deletes=all(call.block,Prism::CallNode).select { _1.receiver&.slice=="cookies" && _1.name==:delete }
  return unless refs.size==1+deletes.size && refs.none?(&:receiver)
  {deletes:deletes.map { _1.location.start_offset },next_count:all(call.block,Prism::NextNode).size}
end

def prefix_evidence(root,facts,c,name)
  callbacks=c["callbacks"]
  indices=callbacks.each_index.select { callbacks[_1]["method"]==name }
  return unless indices.one?
  callbacks.take(indices.first).map do |cb|
    method=cb["method"] or return
    site=c["defined"][method]
    next {method:,assume:"framework CSRF callback preserves cookie value domain"} if !site && method=="verify_authenticity_token"
    return unless site
    path=site["path"]
    src=File.binread("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise unless sha==facts.dig("inputs","files",path)
    nodes=all(Prism.parse(src).value,Prism::DefNode).select { _1.name.to_s==method && _1.location.start_line==site["line"] }
    return unless nodes.one? && all(nodes.first,Prism::CallNode).none? { %i[cookies cookie_jar].include?(_1.name) }
    site.merge(method:,sha:)
  end
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  FileUtils.cp_r(prior,dest)
  added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["match"] && r["old"]=="untyped" && r["hosts"].any?
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    fn=Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode===n && n.name_loc.start_offset==r["byte"] }
    proof=jar_loop(fn) or next
    hosts=facts["controllers"].select { _1.dig("defined",r["name"])==r.slice("path","line") }
    next unless hosts.map { _1["name"] }.sort==r["hosts"].sort
    groups=hosts.group_by { prefix_evidence(root,facts,_1,r["name"]) }
    next if groups.key?(nil) || ENV["REVOKE"]=="callback"
    paths=groups.map { |callbacks,list| {callbacks:,hosts:list.map { _1["name"] }} }
    path="#{dest}/#{r["file"]}"
    text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
    pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    type="::Hash[::String, ::String?]"
    text.sub!(pattern) { "#{$1}#{type}" }
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("owner","name","path","byte","sha").merge(type:,proof:,paths:)
  end
  p added.map { [_1["name"],_1[:type],_1[:paths].map { |v| v[:hosts].size }] }
  File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["recorded callbacks only, original Rack String header split and decode with nil on missing equals",
      "standard CookieJar#each delegates to internal Hash#each; deletion preserves domain",
      "middleware, session, indirect calls, callbacks and later aliases preserve String keys and String or nil values"]}))
end
