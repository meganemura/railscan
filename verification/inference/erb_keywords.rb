# frozen_string_literal: true
require_relative "form_flow"

module ErbKeywords
  module_function
  def read(text)
    s = text.strip
    return unless /\A<%=.*%>\z/.match?(s) && s.scan("<%").size==1
    body = s[3...-2].strip
    body += " end" if body.end_with?(" do")
    tree = Prism.parse(body)
    return unless tree.success? && tree.value.statements.body.size==1
    call = tree.value.statements.body.first
    return unless Prism::CallNode === call && call.arguments
    kw = call.arguments.arguments.last
    return unless Prism::KeywordHashNode === kw
    pairs = kw.elements.map do |a|
      return unless Prism::AssocNode === a && Prism::SymbolNode === a.key
      type = case a.value
      when Prism::StringNode then "::String"
      when Prism::SymbolNode then "::Symbol"
      when Prism::TrueNode,Prism::FalseNode then "bool"
      when Prism::IntegerNode then "::Integer"
      else return
      end
      [a.key.unescaped,type]
    end
    return unless pairs.to_h.size==pairs.size
    [call.name,call.receiver&.slice,pairs.to_h]
  end

  def collect(texts)
    entries = Hash.new { |h,k| h[k]=[] }
    defs = Hash.new { |h,k| h[k]=[] }
    texts.each do |path,s|
      if path.end_with?(".erb")
        s.each_line.with_index(1) do |line,i|
          name,recv,keys = read(line)
          entries[name] << {path:,line:i,recv:,keys:} if name
        end
      elsif path.end_with?(".rb")
        tree = Prism.parse(s)
        raise path unless tree.success?
        FormFlow.definitions(tree.value.statements) do |owner,fn|
          next unless Prism::KeywordRestParameterNode === fn.parameters&.keyword_rest
          defs[fn.name] << [owner,fn,path]
        end
      end
    end
    entries.flat_map do |name,sites|
      methods = defs[name]
      n = texts.values.sum { _1.scan(/(?<!\w)#{Regexp.escape(name)}(?!\w)/).size }
      if methods.size==1
        next [] unless n==sites.size+1 && sites.all? { !_1[:recv] }
      elsif methods.size==2
        next [] unless n==sites.size+3 && sites.all? { _1[:recv] }
        builder = methods.find { _1.first==FormFlow::BUILDER } or next []
        fn = builder[1]
        next [] unless Prism::StatementsNode === fn.body && fn.body.body.size==1
        call = fn.body.body.first
        next [] unless Prism::CallNode === call && call.receiver&.slice=="@template" && call.name==name
        kw = call.arguments&.arguments&.last
        next [] unless Prism::KeywordHashNode === kw && kw.elements.size==1 && Prism::AssocSplatNode === kw.elements.first
        arg = kw.elements.first.value
        next [] unless Prism::LocalVariableReadNode === arg && arg.name==fn.parameters.keyword_rest.name
      else
        next []
      end
      if ENV["PROBE_READS"]!="1"
        next [] if methods.any? do |_,fn,_|
          rest = fn.parameters.keyword_rest.name
          next false unless rest
          nodes = FormFlow.nodes(fn.body)
          uses = nodes.select { |n| n.respond_to?(:name) && n.name==rest }
          splats = nodes.grep(Prism::AssocSplatNode).map(&:value)
          uses.empty? || uses.any? { |u| !(Prism::LocalVariableReadNode === u) || !splats.include?(u) }
        end
      end
      methods.filter_map do |owner,fn,path|
        next unless fn.parameters.keywords.empty? || sites.all? { |s| (s[:keys].keys & fn.parameters.keywords.map { _1.name.to_s }).empty? }
        types = sites.flat_map { _1[:keys].values }.uniq.sort
        next if types.empty?
        type = types.size==1 ? types.first : "("+types.join(" | ")+")"
        {key:[owner,"instance",name.to_s],rest:fn.parameters.keyword_rest.name,type:,sites:,path:}
      end
    end
  end
end
if $PROGRAM_NAME==__FILE__
  app,root,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  ErbKeywords.collect(texts).each do |entry|
    key = entry[:key]
    next if ENV.fetch("HOLD","").split(",").include?(key.last)
    rel = key.first.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
    dst = File.join(out,rel)
    file = File.exist?(dst) ? dst : File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    sig = File.read(file)
    old = sig.split(/^end$/,2).first.lines.map(&:chomp).find { _1.start_with?("  def #{key.last}: ") && _1.include?("**untyped") } or next
    row = data["evidence"].find { _1["key"]==key }
    next if row && row["after"]!=old
    unless row
      row = {"key"=>key,"before"=>old,"boot"=>data["boot"],"origin"=>{"edges"=>[]}}
      data["evidence"] << row
    end
    fresh = old.sub("**untyped","**"+entry[:type])
    row["after"]=fresh
    row["origin"]["keywords"]=entry.merge(assumes:"standard ERB and builder dispatch, complete caller inventory, no dynamic sends, external callers or implicit options; rebuild when any source or route changes")
    FileUtils.mkdir_p(File.dirname(dst))
    File.write(dst,sig.sub(old,fresh))
    p [key,fresh]
  end
  File.write(out+".json",JSON.generate(data))
end
