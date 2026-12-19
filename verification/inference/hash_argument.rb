# frozen_string_literal: true
require_relative "request_forward"
require "front_matter_parser"

module HashArgument
  module_function
  def analyze(call,key,helper,assets)
    return unless call.arguments&.arguments&.size==2 && !call.safe_navigation?
    arg = call.arguments.arguments.last
    if Prism::CallNode === arg && !arg.receiver && !arg.arguments && !arg.block && arg.name.to_s==helper
      return :merged
    end
    return unless Prism::KeywordHashNode === arg && arg.elements.size==1
    pair = arg.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key && pair.key.unescaped==key
    value = pair.value
    return :literal if Prism::StringNode === value
    return unless Prism::CallNode === value && value.name==:[] && Prism::LocalVariableReadNode === value.receiver
    return unless value.arguments&.arguments&.size==1 && Prism::StringNode === value.arguments.arguments.first &&
      value.arguments.arguments.first.unescaped==key && !value.block
    return :asset if !assets.empty? && assets.values.all? { _1[:string] }
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,owner,method,arg,helper,out = ARGV
  data = JSON.parse(File.read(ledger))
  rows = data["evidence"]
  row = rows.find { _1["key"]==[owner,"instance",method] } or raise
  source = rows.select { _1["key"].last==helper && _1.dig("origin","proof","key") }
  raise unless source.size==1
  key = source.first.dig("origin","proof","key")
  type = source.first["after"].split(" -> ").last
  raise unless type=="::Hash[(::Symbol | ::String), ::request_value]"
  pattern = ARGV.fetch(8)
  raise unless pattern.match?(%r{\Aapp/assets/(?:[\w-]+/)+\*\.md\z})
  files = Dir[File.join(app,pattern)].sort
  assets = files.to_h do |file|
    [file.delete_prefix(app+"/"),{sha:Digest::SHA256.file(file).hexdigest,string:FrontMatterParser::Parser.parse_file(file)[key].is_a?(String)}]
  end
  sites = []
  data["sources"].each do |path,sha|
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src)==sha
    next unless src.match?(/\b#{Regexp.escape(method)}\b/)
    raise path unless path.end_with?(".rb")
    tree = Prism.parse(src)
    raise path unless tree.success?
    queue = [tree.value]
    queue.each do |n|
      queue.concat(n.compact_child_nodes)
      next unless Prism::CallNode === n && n.name.to_s==method
      kind = HashArgument.analyze(n,key,helper,assets) or raise path
      raise unless path==source.first["origin"]["path"] if kind==:merged
      raise unless src.include?('Dir.glob(Rails.root.join("'+pattern+'"))') && src.include?("FrontMatterParser::Parser.parse_file") if kind==:asset
      if kind==:asset
        read = n.arguments.arguments.last.elements.first.value.receiver.name.to_s
        raise path unless rows.any? { |r| r.dig("origin","branch_input","path")==path && r["after"].include?("::FrontMatterParser::Parsed "+read) && r.dig("origin","branch_input","rows").any? { |v| v["name"]==r["key"].last } }
      end
      sites << {path:,line:n.location.start_line,kind:}
    end
  end
  raise if sites.empty?
  rel = owner.downcase+".rbs"
  sig = File.read(File.join(root,"sig/sigfactory",rel))
  old = row["after"]
  fresh = old.sub("untyped "+arg,type+" "+arg)
  raise if old==fresh || !sig.include?(old) || File.exist?(out)
  FileUtils.mkdir_p(out)
  raise "diagnostic trial only" unless ENV["PROBE_MIXED"]=="1"
  File.write(File.join(out,rel),sig.sub(old,fresh))
  row["after"]=fresh
  row["origin"]["edges"] << {dispatch:source.first["key"]}
  row["origin"]["hash_argument"] = {sites:,assets:,pattern:,assumes:"all callers in inventory, no dynamic sends, standard parser and closed asset glob, no metadata mutation or alternate loaders; rebuild on input or asset change"}
  File.write(out+".json",JSON.generate(data))
  p [fresh,sites.map { _1[:kind] }.tally]
end
