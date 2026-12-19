# frozen_string_literal: true
require_relative "memo_scope"
module RequestForward
  module_function
  API = "type request_value = ::String | ::Integer | ::Float | bool | nil | ::ActionDispatch::Http::UploadedFile | ::ActionController::Parameters | ::Array[::request_value]\n"
  def direct(call)
    return unless Prism::CallNode === call && call.receiver && !call.block && call.arguments&.arguments&.size==1
    arg = call.arguments.arguments.first
    return unless Prism::CallNode === arg && arg.name==:[] && !arg.block && !arg.safe_navigation? && arg.arguments&.arguments&.size==1
    return unless Prism::CallNode === arg.receiver && arg.receiver.slice=="params" && !arg.receiver.receiver
    return unless Prism::SymbolNode === arg.arguments.arguments.first
    {site:call.location.start_offset,selector:call.name.to_s,index:arg.arguments.arguments.first.unescaped,conditional:call.safe_navigation?}
  end
  def forward(fn)
    return unless fn.parameters&.requireds&.size==1 && fn.parameters.compact_child_nodes.size==1
    param = fn.parameters.requireds.first
    return unless Prism::RequiredParameterNode === param && Prism::StatementsNode === fn.body && fn.body.body.size==1
    expr = fn.body.body.first
    return unless Prism::OrNode === expr
    each = expr.right
    return unless Prism::CallNode === each && each.name==:any? && Prism::BlockNode === each.block
    block = each.block
    return unless Prism::ItParametersNode === block.parameters && block.body&.body&.size==1
    call = block.body.body.first
    return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.size==2
    first,last = call.arguments.arguments
    return unless Prism::ItLocalVariableReadNode === first && Prism::LocalVariableReadNode === last && last.name==param.name && last.depth==1
    return if expr.left.breadth_first_search { |n| n.type.to_s.match?(/write|target|block|lambda|yield/) }
    [param.name.to_s,call]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,facts,align,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest==data["boot"]
  owners = Hash.new { |h,k| h[k]=[] }
  JSON.parse(File.read(facts))["namespaces"].each do |ns|
    ns["defined_methods"].to_a.each { |m| owners[m["name"]] << ns["name"] unless m["singleton"] }
  end
  pairs = JSON.parse(File.read(align)).to_h { [_1["path"],_1] }
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  count = ->(name){ texts.values.sum { _1.scan(/(?<!\w)#{Regexp.escape(name)}(?!\w)/).size } }
  entries = {}
  texts.each do |path,src|
    next unless path.start_with?("app/controllers/") && path.end_with?(".rb")
    queue = [Prism.parse(src).value]
    queue.each do |n|
      queue.concat(n.compact_child_nodes)
      input = RequestForward.direct(n) or next
      name = input[:selector]
      next unless owners[name].size==1 && count.call(name)==2
      entries[[owners[name].first,name]]=input.merge(path:,receiver:n.receiver.slice,dispatch:"unique boot candidate, unverified receiver")
    end
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  texts.each do |path,src|
    next unless path.start_with?("app/models/") && pairs[path] && path.end_with?(".rb")
    raise unless pairs[path]["sha"]==data["sources"][path]
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    sig = File.read(file)
    Prism.parse(src).value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      next unless Prism::StatementsNode === cls.body && sig.lines[1].start_with?("class ::#{owner} <")
      defs = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
      defs.each do |fn|
        input = entries[[owner,fn.name.to_s]] or next
        param,call = RequestForward.forward(fn)
        next unless call && count.call(call.name.to_s)==2
        site = [call.location.start_offset,call.location.end_offset,call.name.to_s]
        hits = pairs[path]["pairs"].select { |k,*| k==site }
        next unless hits.size==1 && hits.first.drop(1).all? { _1["method_decls"]==["::#{owner}##{call.name}"] }
        target = defs.find { _1.name==call.name }
        next unless target && target.parameters&.requireds&.size==2 && target.parameters.compact_child_nodes.size==2
        second = target.parameters.requireds.last.name.to_s
        [[fn.name,param],[call.name,second]].each do |name,arg|
          key = [owner,"instance",name.to_s]
          old = sig.lines.map(&:chomp).find { _1.match?(/^  (?:private )?def #{Regexp.escape(name)}: \(.*\buntyped #{arg}\)/) } or next
          e = data["evidence"].find { _1["key"]==key }
          next if e && e["after"]!=old
          unless e
            e = {"key"=>key,"boot"=>data["boot"],"before"=>old,"origin"=>{"edges"=>[]}}
            data["evidence"] << e
          end
          fresh = old.sub("untyped "+arg+")","::request_value "+arg+")")
          e["after"]=fresh
          e["origin"]["request"] = {input:,path:,site:,api:Digest::SHA256.hexdigest(RequestForward::API),
            assumes:"standard query, multipart and JSON request values only, no middleware injection or external/reflective calls, boot selector dispatch; withdraw on caller, parser or lookup change"}
          e["origin"]["edges"] << {dispatch:[owner,"instance",fn.name.to_s]} if name==call.name
          sig = sig.sub(old,fresh)
          dst = File.join(out,rel)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,sig)
          File.write(File.join(out,"request_value.rbs"),RequestForward::API)
          p fresh
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
