# frozen_string_literal: true
require_relative "forwarded_keys"

module ErbBlockDomain
  module_function
  def site(line,name,arity)
    return unless line.strip.match?(/\A<%=\s+#{name}\b.* do %>\z/) && line.scan("<%").one?
    parse = Prism.parse(line.strip[3...-2]+" end")
    return unless parse.success? && parse.value.statements.body.one?
    call = parse.value.statements.body.first
    return unless Prism::CallNode === call && !call.receiver && call.name==name && Prism::BlockNode === call.block
    args = (call.arguments&.arguments || []).dup
    keys = {}
    if Prism::KeywordHashNode === args.last
      _,_,keys = ErbKeywords.read(line)
      return unless keys
      args.pop
    end
    return unless args.size==arity && args.all? { Prism::StringNode === _1 }
    keys
  end

  def sites(texts,fn,path)
    p = fn.parameters
    return unless p && p.block && p.keyword_rest&.name && p.optionals.empty? && !p.rest && p.posts.empty?
    name = fn.name
    rx = /\b#{name}\b/
    hits = []
    texts.each do |file,src|
      next unless src.match?(rx)
      next if file==path && src.scan(rx).one?
      return unless file.end_with?(".erb")
      src.each_line.with_index(1) do |line,i|
        next unless line.match?(rx)
        if (keys = site(line,name,p.requireds.size))
          hits << [file,i,keys]
          next
        end
        return unless line.scan(rx).one?
        # Only static render paths and literal keyword values can be non-send occurrences.
        if line.include?("\"#{name}\"")
          tree = Prism.parse(line.strip[3...-2])
          return unless line.strip.start_with?("<%=") && line.strip.end_with?("%>") && tree.success?
          node = tree.value.statements.body.first
          return unless tree.value.statements.body.one? && Prism::CallNode === node &&
            (node.name==:render || ErbKeywords.read(line)) && !node.block &&
            !tree.value.breadth_first_search { |x| Prism::CallNode === x && %i[send public_send method].include?(x.name) }
          next
        end
        return
      end
    end
    hits unless hits.empty?
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  texts = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  texts.each do |path,s|
    next unless path.start_with?("lib/") && path.end_with?(".rb") && s.include?("**")
    FormFlow.definitions(Prism.parse(s).value.statements) do |owner,fn|
      key = [owner,"instance",fn.name.to_s]
      prior = d["evidence"].find { _1["key"]==key } or next
      hits = ErbBlockDomain.sites(texts,fn,path) or next
      p = fn.parameters
      keys = hits.flat_map { _1.last.keys }.uniq
      next unless ForwardedKeys.absences(fn,keys)==[]
      file = owner.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
      dst = File.join(out,file)
      sig = File.read(File.exist?(dst) ? dst : File.join(root,file))
      before = after = prior["after"]
      raise unless sig.lines.map(&:chomp).include?(before)
      p.requireds.each { |x| after = after.sub("untyped #{x.name}","::String #{x.name}") }
      p.keywords.each do |x|
        next unless Prism::OptionalKeywordParameterNode === x && Prism::StringNode === x.value && !keys.include?(x.name.to_s)
        after = after.sub("#{x.name}: untyped","#{x.name}: ::String")
      end
      types = hits.flat_map { _1.last.values }.uniq
      after = after.sub("**untyped ","**#{types.first} ") if types.one? && p.keywords.empty?
      next if before==after
      puts after
      sig = sig.sub(before){ after }
      RBS::Parser.parse_signature(sig)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,sig)
      d["evidence"].delete(prior)
      d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
        "origin"=>{prior:,path:,hits:,assumes:"Ordinary helper dispatch, static render paths and literal keyword values are not reflective calls. Only scanned block sites; revoke on template, source set, dynamic invocation, signature, default or dispatch changes."}}
    end
  end
  File.write(out+".json",JSON.generate(d))
end
