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
raise if File.exist?(out+".json")
hold=ENV.fetch("HOLD","").split(",")
def exits(node)
  case node
  when Prism::StatementsNode then exits(node.body.last)
  when Prism::IfNode then exits(node.statements)+exits(node.subsequent)
  when Prism::ElseNode then exits(node.statements)
  when nil, Prism::NilNode then ["nil"]
  when Prism::CallNode
    return ["unknown"] if node.safe_navigation?
    receiver=node.receiver
    if !receiver && %i[link_to image_tag button_to form_with sanitize pluralize].include?(node.name)
      [node.name.to_s]
    elsif receiver.is_a?(Prism::CallNode) && !receiver.receiver && receiver.name==:tag &&
        !receiver.arguments && !receiver.block && %i[button div ol style li nav dl span].include?(node.name)
      ["tag"]
    else
      ["unknown"]
    end
  else ["unknown"]
  end
end
manifest={}
results=[]
writes={}
paths.grep(%r{\Aapp/helpers/.*\.rb\z}).each do |path|
  manifest[path]=Digest::SHA256.file(root+"/"+path).hexdigest
  parsed=Prism.parse_file(root+"/"+path)
  raise unless parsed.success?
  mod=parsed.value.statements.body.fetch(0)
  next unless mod.is_a?(Prism::ModuleNode) && mod.body
  owner=mod.constant_path.slice
  rel=path.delete_prefix("app/helpers/")+"s"
  src=File.read(base+"/"+rel)
  raise owner unless src.match?(/^module ::#{Regexp.escape(owner)}\b/)
  lines=src.lines
  mod.body.body.grep(Prism::DefNode).each do |m|
    next if m.receiver
    deps=exits(m.body)
    deps << "nil" if deps.include?("sanitize")
    row={owner:,method:m.name,path:,line:m.location.start_line,deps:}
    results << row
    flow=m.breadth_first_search{|n| %i[return_node break_node yield_node].include?(n.type)}
    if flow
      guard,tail,*rest=m.body.body
      bare=guard.statements.body if guard.is_a?(Prism::IfNode) && guard.statements
      next row[:hold]="control" unless rest.empty? && tail && bare&.one? && bare.first.is_a?(Prism::ReturnNode) &&
        !bare.first.arguments && !guard.subsequent && [guard.predicate,tail].none?{|part| part.breadth_first_search{|n| %i[return_node break_node yield_node].include?(n.type)}}
      deps << "nil"
    end
    next row[:hold]="exit" if deps.include?("unknown") || deps.all?("nil")
    next row[:hold]="revoked" unless (deps & hold).empty?
    ids=lines.each_index.select{|i| lines[i].start_with?("  def #{m.name}: ")}
    next row[:hold]="signature" unless ids.one? && lines[ids.first].end_with?(" -> untyped\n")
    row[:type]=deps.include?("nil") ? "::String?" : "::String"
    row[:before]=lines[ids.first]
    lines[ids.first]=row[:before].sub(/untyped$/,row[:type])
  end
  RBS::Parser.parse_signature(lines.join)
  writes[rel]=lines.join if src!=lines.join
end
FileUtils.cp_r(base,out)
writes.each{|rel,data| File.write(out+"/"+rel,data)}
ledger={boot:,manifest:,hold:,results:,verified:false,rename:false,
  assumptions:["stable helper inclusion, no overrides or refinements","standard Rails view tag, link, image, button, form and pluralize return strings, sanitize returns String or nil","ordinary capture and caller blocks, no nonlocal exits"]}
File.write(out+".json",JSON.pretty_generate(ledger))
p results.group_by{|r| r[:hold] || r[:type]}.transform_values{|rs|rs.map{|r|r[:method]}}
