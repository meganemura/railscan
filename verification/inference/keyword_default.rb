# frozen_string_literal: true
require_relative "aligned_exit"

module KeywordDefault
  module_function
  def gather(texts,controller,selector,keyword)
    rows = []
    texts.each do |path,src|
      next unless src.include?(selector)
      return if !path.end_with?(".rb") && src.match?(/\.#{Regexp.escape(selector)}\b/)
      next unless path.end_with?(".rb")
      tree = Prism.parse(src)
      return unless tree.success?
      q = [tree.value]
      q.each { q.concat(_1.compact_child_nodes) }
      q.grep(Prism::CallNode).each do |call|
        next unless call.name.to_s == selector
        if !call.arguments && !call.block
          rows << {path:,site:call.location.start_offset,kind:"possible omitted",receiver:call.receiver&.slice}
          next
        end
        return unless call.receiver && !call.block && call.arguments&.arguments&.one?
        kw = call.arguments.arguments.first
        return unless Prism::KeywordHashNode === kw && kw.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
        values = kw.elements.select { _1.key.unescaped == keyword }
        return if values.size > 1
        value = values.first&.value
        kind = if !value
          "omitted"
        elsif Prism::HashNode === value && value.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key && Prism::StringNode === _1.value }
          value.elements.empty? ? "empty" : "literal"
        elsif path == controller && Prism::CallNode === value && value.slice == keyword && !value.receiver && !value.arguments && !value.block
          "producer"
        else
          return
        end
        rows << {path:,site:call.location.start_offset,kind:,receiver:call.receiver.slice}
      end
    end
    rows if rows.any? { _1[:kind]=="producer" }
  end
end

if $PROGRAM_NAME == __FILE__
  app,dir,ledger,path,rel,controller,selector,keyword,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src) == sha
    [file,src]
  end
  rows = KeywordDefault.gather(texts,controller,selector,keyword) or raise "open"
  owner,producer = [path,controller].map { Prism.parse(texts.fetch(_1)).value.statements.body.first }
  fn = owner.body.body.grep(Prism::DefNode).select { _1.name.to_s==selector && !_1.receiver }
  raise unless fn.one?
  opt = fn.first.parameters.keywords.find { _1.name.to_s==keyword }
  raise unless Prism::OptionalKeywordParameterNode === opt && Prism::HashNode === opt.value && opt.value.elements.empty?
  key = [owner.constant_path.slice,"instance",selector]
  dep = [producer.constant_path.slice,"instance",keyword]
  type = "::Hash[(::Symbol | ::String), ::request_value]"
  contract = AlignedExit.contracts(dir).fetch(dep)
  raise unless contract[:types].uniq == [type.delete("()")]
  entries = data["evidence"].select { _1["key"] == key }
  raise unless entries.one? && data["evidence"].any? { _1["key"]==dep }
  entry = entries.first
  sig = File.read(File.join(dir,rel))
  old = entry["after"]
  raise unless sig.lines.map(&:chomp).count(old)==1 && old.include?("?#{keyword}: untyped")
  entry["after"] = old.sub("?#{keyword}: untyped","?#{keyword}: #{type}")
  entry["origin"]["edges"] << {"dispatch"=>dep,"contract"=>contract}
  entry["origin"]["input"] = {keyword:,rows:,default:opt.location.start_offset,
    assumes:"closed direct and fixture calls; inherited producer unchanged. Fresh empty maps and symbol/string literals fit request_value at entry. Revoke for additional dynamic or external calls, overrides or changed defaults."}
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig.sub(old,entry["after"]))
  File.write(out+".json",JSON.generate(data))
  p [entry["after"],rows.map { _1[:kind] }.tally]
end
