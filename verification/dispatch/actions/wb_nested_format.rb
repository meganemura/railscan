require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","app/views")
templates=Dir[root+"/app/views/**/*.{erb,jbuilder}"].to_h{|p|[p.delete_prefix(root+"/"),Digest::SHA256.file(p).hexdigest]}
def exits(node,fmt,trace,stable)
  case node
  when Prism::StatementsNode then exits(node.body.last,fmt,trace,stable)
  when Prism::BeginNode
    raise if node.ensure_clause || node.else_clause || node.rescue_clause.subsequent
    exits(node.statements,fmt,trace,stable)+exits(node.rescue_clause.statements,fmt,trace,stable)
  when Prism::IfNode
    exits(node.statements,fmt,trace,stable)+exits(node.subsequent,fmt,trace,stable)
  when Prism::ElseNode then exits(node.statements,fmt,trace,stable)
  when nil then ["nil"]
  when Prism::CallNode
    raise if node.receiver
    dep=node.name.to_s
    trace << [node.location.start_line,fmt,dep]
    case node.name
    when :respond_to
      raise unless node.block.parameters.slice=="|format|"
      node.block.body.body.flat_map do |handler|
        raise unless handler.receiver.slice=="format" && !handler.block.parameters
        exits(handler.block.body,handler.name,trace,stable)
      end
    when :render
      trace << [node.location.start_line,fmt,node.arguments&.slice&.start_with?("json:") ? "json_body" : "template"]
      ["::String"]
    when :head then ["true"]
    when :redirect_to then ["::Integer"]
    when :render_errors
      fmt==:json && stable ? ["::String"] : ["true","::String"]
    else raise dep
    end
  else raise node.type.to_s
  end
end
rows=[]
writes={}
{"books"=>%i[create update],"books/searches"=>[:show],"leafables"=>%i[create update destroy],
 "users/profiles"=>%i[update ensure_current_password_confirms_sign_in_changes]}.each do |file,names|
  path="app/controllers/#{file}_controller.rb"
  ast=Prism.parse_file(root+"/"+path)
  raise unless ast.success?
  cls=ast.value.statements.body.first
  rel=file+"_controller.rbs"
  sig=File.read(base+"/"+rel)
  raise unless sig.include?("class ::#{cls.constant_path.slice} ")
  names.each do |name|
    defs=cls.body.body.grep(Prism::DefNode).select{|m|m.name==name}
    raise unless defs.one?
    body=defs.first.body
    raise if body.breadth_first_search{|n|%i[return_node break_node yield_node].include?(n.type)}
    trace=[]
    types=exits(body,nil,trace,!hold.include?("stable")).uniq
    deps=trace.map(&:last).uniq
    if deps.include?("render_errors")
      raise unless sig.match?(/^  private def render_errors: .* -> \(true \| ::String\)$/)
      deps+=["respond_to","json_body"]
      deps << "head" if trace.any?{|_,f,d|d=="render_errors" && (f!=:json || hold.include?("stable"))}
    end
    revoked=deps & hold
    rows << {path:,name:,trace:,deps:,types:,revoked:}
    next unless revoked.empty?
    lines=sig.lines.grep(/^  (?:private )?def #{name}: /)
    raise unless lines.one? && lines.first.end_with?(" -> untyped\n")
    type=types.one? ? types.first : "("+types.join(" | ")+")"
    sig.sub!(lines.first,lines.first.sub(/untyped$/,type))
  end
  RBS::Parser.parse_signature(sig)
  writes[rel]=sig
end
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
writes.each{|rel,data|File.write(out+"/"+rel,data)}
File.write(out+".json",JSON.pretty_generate({boot:,templates:,rows:,hold:,verified:false,rename:false,
 assumptions:["fixed direct controller exits only; no custom renderer, streaming, nonlocal exit or override",
 "normal ERB and Jbuilder bodies are strings, default redirect integer, head true",
 "nested JSON renegotiates identical formats on unchanged request unless stable revoked",
 "other exceptions propagate; rescue branch included"]}))
p rows.map{|r|[r[:name],r[:types],r[:revoked]]}
