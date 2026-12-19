require_relative "forward_exit"

# A finite normal-exit summary for a GET helper with a decreasing redirect counter.
def body_summary(tree)
  methods=all(tree,Prism::DefNode).group_by(&:name)
  return unless methods[:try_fetch]&.one? && methods[:fetch]&.one?
  wrapper=methods[:try_fetch].first
  request=methods[:fetch].first
  return unless wrapper.body.statements.slice=="fetch(url, *args)" &&
    wrapper.body.rescue_clause.statements.slice=="nil" && !wrapper.body.rescue_clause.subsequent &&
    !wrapper.body.else_clause && !wrapper.body.ensure_clause
  return unless request.parameters.optionals.first.slice=="method = :get" &&
    request.body.body.first.slice.include?("if limit <= 0")
  last=request.body.body.last
  return unless Prism::CaseNode===last && !last.else_clause && last.predicate.slice=="res"
  ok,redirect=last.conditions
  return unless last.conditions.size==2 && ok.conditions.map(&:slice)==["Net::HTTPSuccess"] && ok.statements.slice=="res" &&
    redirect.conditions.map(&:slice)==["Net::HTTPRedirection"] &&
    redirect.statements.body.last.slice=="fetch(newuri.to_s, :get, {}, nil, headers, limit - 1)"
  returns=all(request,Prism::ReturnNode)
  return unless returns.all? { _1.slice=="return nil" }
  writes=all(request,Prism::LocalVariableWriteNode).select { _1.name==:res }
  return unless writes.size==2 && writes.first.value.slice=="nil" && Prism::CaseNode===writes.last.value
  get=writes.last.value.conditions.first
  return unless get.conditions.map(&:slice)==[":get"]
  send=get.statements.body.last
  return unless send.name==:request && send.block.body.body.first.slice=='body = "".b' && send.block.body.body.last.slice=="r.body = body"
  {success:ok.location.start_line,redirect:redirect.location.start_line,nil_exits:returns.map { _1.location.start_line },
    body:send.block.body.slice,exception:wrapper.body.rescue_clause.exceptions.map(&:slice)}
end

def value_map(fn,fetch)
  env={}
  writes=all(fn,Prism::LocalVariableWriteNode)
  fn.body.body.each do |node|
    if Prism::LocalVariableWriteNode===node && node.value.slice=="#{node.name}.to_i" &&
        writes.count { _1.name==node.name }==1
      env[node.name]=["::Integer",node.location.end_offset,node.slice]
    elsif fetch && Prism::IfNode===node && !node.subsequent && node.statements.body.first.slice.start_with?("raise ") &&
        Prism::CallNode===node.predicate && node.predicate.name==:!
      assign=all(node.predicate,Prism::LocalVariableWriteNode)
      next unless assign.one?
      binding=assign.first
      next unless node.predicate.slice=="!(#{binding.slice})" && writes.count { _1.name==binding.name }==1
      call=binding.value
      next unless Prism::CallNode===call && call.name==fetch.name && Prism::LocalVariableReadNode===call.receiver
      defs=writes.select { _1.name==call.receiver.name }
      next unless defs.one? && defs.first.value.slice.match?(/\AUser\.where\(.*\)\.first!\z/)
      env[binding.name]=["::String",node.location.end_offset,node.slice]
    end
  end
  env
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  rows=JSON.parse(File.read(prefix+".json"))
  deps={}
  read=lambda do |path|
    src=File.binread("#{root}/#{path}")
    deps[path]=Digest::SHA256.hexdigest(src)
    raise unless deps[path]==facts.dig("inputs","files",path)
    Prism.parse(src).value
  end
  proof=body_summary(read.call("extras/sponge.rb"))
  fetch=all(read.call("app/models/user.rb"),Prism::DefNode).find { _1.name==:fetched_avatar }
  raise unless fetch.body.body.last.slice=="s.try_fetch(url)&.body.presence" &&
    all(fetch,Prism::LocalVariableWriteNode).select { _1.name==:s }.map { _1.value.slice }==["Sponge.new"] &&
    all(fetch,Prism::ReturnNode).empty?
  tree=read.call("app/controllers/avatars_controller.rb")
  fn=all(tree,Prism::DefNode).find { _1.name==:show }
  env=value_map(fn,proof && ENV["REVOKE"]!="body" ? fetch : nil)
  FileUtils.cp_r(prior,dest)
  added=[]
  rows.select { _1["owner"]=="::AvatarsController" && _1["match"] }.each do |r|
    node=all(tree,Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
    next unless node.parameters && node.parameters.requireds.any? && !node.receiver
    calls=all(tree,Prism::CallNode).select { _1.name==node.name }
    next unless calls.one? && all(fn,Prism::CallNode).include?(calls.first) && !calls.first.receiver
    call=calls.first
    path="#{dest}/#{r["file"]}"
    text=File.read(path)
    line=text.lines.find { _1.start_with?("  private def #{node.name}: ") }
    next unless line && ENV["ENTRY"]=="private"
    replacement=line.dup
    node.parameters.requireds.zip(call.arguments.arguments).each do |arg,actual|
      next unless Prism::LocalVariableReadNode===actual
      type,offset,guard=env[actual.name]
      next unless type && offset<=call.location.start_offset
      next unless replacement.sub!(/\buntyped #{arg.name}\b/,"#{type} #{arg.name}")
      added<<{owner:r["owner"],name:node.name,byte:arg.location.start_offset,call:call.location.start_offset,type:,guard:}
    end
    text.sub!(line,replacement)
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
  p added.map { _1.values_at(:name,:type) }
  File.write(dest+".json",JSON.pretty_generate({added:,deps:,proof:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["private methods entered only by indexed show calls, no reflective entry or hidden writes",
      "String/Nil to_i, standard User finder, Net HTTP GET body and presence, no overridden dispatch",
      "redirect preserves GET and decreases limit; nil and rescued failures exit via raise before helper calls"]}))
end
