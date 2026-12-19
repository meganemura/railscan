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
rows=[]
writes={}
paths.grep(%r{^app/controllers/.*_controller\.rb$}).each do |path|
  ast=Prism.parse_file(root+"/"+path)
  raise unless ast.success?
  cls=ast.value.statements.body.first
  next unless cls.is_a?(Prism::ClassNode) && cls.body
  cls.body.body.grep(Prism::DefNode).each do |m|
    next unless !m.receiver && m.body.is_a?(Prism::StatementsNode)
    tail=m.body.body.last
    next unless tail.is_a?(Prism::CallNode) && tail.name==:respond_to && !tail.receiver
    row={path:,owner:cls.constant_path.slice,method:m.name,line:tail.location.start_line,reason:"non-bare"}
    rows << row
    b=tail.block
    next if tail.arguments || !b.is_a?(Prism::BlockNode) || !b.body.is_a?(Prism::StatementsNode)
    next unless b.parameters&.slice=="|format|"
    contracts=b.body.body.map do |n|
      next unless n.is_a?(Prism::CallNode) && n.receiver.is_a?(Prism::LocalVariableReadNode) &&
        n.receiver.name==:format && !n.arguments && %i[html json md].include?(n.name)
      next ["bare","nil"] unless n.block
      handler=n.block
      next unless ENV["HANDLERS"]=="1" && handler.is_a?(Prism::BlockNode) && !handler.parameters &&
        handler.body.is_a?(Prism::StatementsNode) && handler.body.body.one?
      call=handler.body.body.first
      next unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block && call.arguments
      case call.name
      when :head then ["head","true"]
      when :redirect_to then ["redirect","::Integer"] if call.arguments.arguments.one?
      when :render then ["json_body","::String"] if n.name==:json && call.arguments.slice.start_with?("json:")
      end
    end
    next if contracts.any?(&:nil?)
    row[:contracts]=contracts
    type=contracts.map(&:last).uniq.join(" | ")
    type="("+type+")" if type.include?("|")
    next if m.breadth_first_search{|n|%i[return_node break_node yield_node].include?(n.type)}
    row[:formats]=b.body.body.map(&:name)
    row[:reason]="revoked"
    next unless (hold & (["collector"]+contracts.map(&:first)+row[:formats].map(&:to_s))).empty?
    rel=path.delete_prefix("app/controllers/")+"s"
    sig=writes[rel]||File.read(base+"/"+rel)
    raise unless sig.include?("class ::#{row[:owner]} ")
    lines=sig.lines.grep(/^  (?:private )?def #{Regexp.escape(m.name.to_s)}: /)
    raise unless lines.one? && lines.first.end_with?(" -> untyped\n")
    writes[rel]=sig.sub(lines.first,lines.first.sub(/untyped$/,type))
    row[:reason]="normal #{type}"
  end
end
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
writes.each{|rel,sig|RBS::Parser.parse_signature(sig);File.write(out+"/"+rel,sig)}
File.write(out+".json",JSON.pretty_generate({boot:,hold:,rows:,verified:false,rename:false,
  assumptions:["ordinary Rails MimeResponds collector with registered formats, standard head true, default redirect integer, JSON body string, no custom wrappers",
    "unmatched formats raise, bare selected variant has no response proc",
    "direct method exit only, not process_action or implicit rendering"]}))
p rows.map{|r|r.values_at(:owner,:method,:reason)}
