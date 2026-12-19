# frozen_string_literal: true
require_relative "erb_keywords"
require_relative "aligned_exit"

module FormExit
  module_function
  def tail(fn)
    return unless Prism::StatementsNode === fn.body
    call = fn.body.body.last
    return unless Prism::CallNode === call && call.name==:form_with && !call.receiver && Prism::BlockArgumentNode === call.block
    return if fn.body.breadth_first_search { %i[return_node begin_node block_node yield_node].include?(_1.type) }
    call
  end
  def view(line,name)
    src = line.strip.sub(/ do \|\w+\| %>\z/," do %>")
    n,recv,keys = ErbKeywords.read(src)
    return unless n==name && !recv && !keys.empty?
    return if line.match?(/\b(?:break|return|throw)\b/)
    keys
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,form,tags,gap,out = ARGV
  raise if File.exist?(out)
  hashes = [form,tags].map { Digest::SHA256.file(_1).hexdigest }
  raise unless hashes==%w[8c4bb4a063c3bda744c04908dc9ee29415ae5a3ba2d9c0f9b6e769f542e09c04 a33d9043e56ae66514e454d9d46b1cf46a9d84f79c01441c09b9378ce88d4cd6]
  data = JSON.parse(File.read(ledger))
  gaps = JSON.parse(File.read(gap))
  raise unless gaps["boot"]==data["boot"]
  files = Dir.glob("{app,test,lib,db,config}/**/*.{rb,erb,haml,slim,builder,jbuilder}",base:app).sort.to_h { [_1,File.read(File.join(app,_1))] }
  raise unless gaps["sources"].all? { |p,h| Digest::SHA256.hexdigest(files.fetch(p))==h }
  files.each do |path,src|
    next unless path.start_with?("app/helpers/") && path.end_with?(".rb") && src.include?("form_with")
    raise unless data["sources"][path]==Digest::SHA256.hexdigest(src)
    file = path.delete_prefix("app/helpers/").delete_suffix(".rb")+".rbs"
    original = sig = File.read(File.join(root,file))
    FormFlow.definitions(Prism.parse(src).value.statements) do |owner,fn|
      call = FormExit.tail(fn) or next
      name = fn.name.to_s
      next unless sig.lines[1].split[1]=="::"+owner && src.scan(name).one?
      sites = []
      valid = files.all? do |p,s|
        next true if p==path || !s.include?(name)
        next false unless p.end_with?(".erb") && !s.match?(/\b(?:break|return|throw)\b/)
        s.lines.each_with_index.all? do |line,i|
          next true unless line.include?(name)
          keys = FormExit.view(line,fn.name)
          next false unless keys && line.scan(name).one?
          sites << [p,Digest::SHA256.hexdigest(s),i+1,keys]
          true
        end
      end
      next unless valid && sites.any?
      key = [owner,"instance",name]
      next if data["evidence"].any? { _1["key"]==key }
      before = sig.lines.map(&:chomp).grep(/^  def #{name}: .* -> untyped$/).first or next
      after = before.delete_suffix("untyped")+"::String"
      rest = fn.parameters.keyword_rest
      types = sites.flat_map { _1.last.values }.uniq
      if rest && !rest.name && types.one? && fn.parameters.keywords.empty?
        after = after.sub("**untyped","**#{types.first}")
      end
      puts after
      sig = sig.sub(before) { after }
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,hashes:,sites:,offset:call.location.start_offset,
          held:gaps["entries"].select { _1["use"]==name },
          assumes:"Standard Rails form_with with and without capture returns String on normal exit. No custom builder, dynamic entry, nonlocal escape or override. Nil input remains possible; no conclusion on normal reachability. Revoke on view set, helper, API or dispatch changes."}}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
