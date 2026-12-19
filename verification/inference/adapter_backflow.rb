# frozen_string_literal: true
require_relative "adapter_yield"
require_relative "short_exits"

module AdapterBackflow
  module_function
  def arguments(n,path,indexes)
    args = n.arguments&.arguments&.dup or return
    args.pop if Prism::KeywordHashNode === args.last
    args.map do |a|
      case a
      when Prism::NilNode then ["nil",a.location.start_offset]
      when Prism::StringNode then ["::String",a.location.start_offset]
      when Prism::CallNode
        w = ShortExits.witness(a,path,indexes) or return
        t = w[:call]["return_type"]
        return unless t && t.match?(/\A(?:\(::\w+ \| nil\)|::\w+\??)\z/)
        [t,w]
      else return
      end
    end
  end

  Span = Struct.new(:name,:location)
  def dispatch(call,path,indexes)
    return ShortExits.witness(call,path,indexes) unless Prism::BlockNode === call.block
    last = call.closing_loc || call.arguments&.location || call.message_loc
    return unless last && last.end_offset<=call.block.location.start_offset
    span = Span.new(call.name,call.location.copy(length:last.end_offset-call.location.start_offset))
    hits = indexes.map do |index|
      positions = [span,call].select do |item|
        loc = item.location
        k = [item.name.to_s,{"line"=>loc.start_line,"column"=>loc.start_character_column},
          {"line"=>loc.end_line,"column"=>loc.end_character_column}]
        index.dig(path,k)&.any?
      end
      return unless positions.one?
      options = positions.filter_map { ShortExits.witness(_1,path,[index]) }
      return unless options.one?
      options.first
    end
    return unless hits.size==2 && hits.map { _1[:call] }.uniq.one?
    {keys:hits.map { _1[:key] },call:hits.first[:call],block_end:call.location.end_offset}
  end

  def read(texts,key,indexes)
    owner,_,name = key
    sites = []
    texts.each do |path,s|
      next unless s.match?(/\b#{name}\b/)
      unless path.end_with?(".rb")
        return if s.match?(/\.#{name}\b/)
        next
      end
      tree = Prism.parse(s)
      raise unless tree.success?
      nodes = [tree.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::CallNode).each do |call|
        next unless call.name.to_s==name
        witness = dispatch(call,path,indexes) or return
        next unless witness[:call]["method_decls"].include?("::#{owner}##{name}")
        values = arguments(call,path,indexes) or return
        sites << [path,witness,values]
      end
    end
    sites unless sites.empty?
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,a,b,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  indexes = [a,b].map { ShortExits.index(_1) }
  texts = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  rows = d["evidence"]
  rows.dup.each do |prior|
    key = prior["key"]
    o = prior["origin"]
    next unless o.is_a?(Hash) && o["arg"]=="::"+key.first && o["write"] && prior["after"].include?("[Result]")
    sites = AdapterBackflow.read(texts,key,indexes) or next
    fn = Prism.parse(texts.fetch(o["path"])).value.breadth_first_search { |x| Prism::DefNode === x && x.name.to_s==key.last }
    next unless fn && fn.parameters.optionals.empty? && !fn.parameters.rest && fn.parameters.posts.empty?
    params = fn.parameters.requireds
    next unless sites.all? { _1.last.size==params.size }
    file = AdapterYield.rel(key.first)
    sig = File.read(File.join(root,file))
    before = after = prior["after"]
    raise unless sig.lines.map(&:chomp).include?(before)
    params.each_with_index do |p,i|
      next if ENV["HOLD_POSITION"]==i.to_s
      types = sites.map { _1.last[i].first }.uniq
      next unless types.one?
      after = after.sub("untyped #{p.name}","#{types.first} #{p.name}")
    end
    next if after==before
    puts after
    sig = sig.sub(before){ after }
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
    rows.delete(prior)
    rows << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
      "origin"=>{prior:,sites:,held:ENV["HOLD_POSITION"],assumes:"Only indexed direct sends, paired declaration includes adapter; no dynamic callers. Keep nullable arguments even under application guards. Revoke on input, dispatch, writer or caller change."}}
  end
  File.write(out+".json",JSON.generate(d))
end
