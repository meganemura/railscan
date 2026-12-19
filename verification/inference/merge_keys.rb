# frozen_string_literal: true
require_relative "request_forward"
module MergeKeys
  module_function
  def single(fn)
    fn.body.body.first if fn && Prism::StatementsNode === fn.body && fn.body.body.size==1
  end
  def shape(fn,defs)
    merge = single(fn)
    return unless Prism::CallNode === merge && merge.name==:merge && !merge.safe_navigation? && !merge.block && merge.arguments&.arguments&.size==1
    recv = merge.receiver
    return unless Prism::CallNode === recv && !recv.receiver && !recv.arguments && !recv.block
    base = single(defs[recv.name])
    return unless Prism::HashNode === base && base.elements.size==1
    pair = base.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
    key = pair.key.unescaped
    return unless /\A[a-z_]\w*\z/.match?(key) && pair.value.slice.match?(/\A\w+\.model_name\.human\z/)
    permit = merge.arguments.arguments.first
    return unless permit.slice.match?(/\Aparams\.fetch\(:\w+, \{\}\)\.permit\(:#{key}\)\z/)
    {key:,base:recv.name,site:merge.location.start_offset,
     initial:"{ #{key}: ::String }",result:"{ #{key}: ::String, ?\"#{key}\" => ::request_value }"}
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
  dir = File.join(root,"sig/sigfactory")
  raise unless File.read(File.join(dir,"request_value.rbs"))==RequestForward::API
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  texts.each do |path,src|
    next unless path.start_with?("app/controllers/") && path.end_with?(".rb") && src.include?(".permit(")
    rel = path.delete_prefix("app/controllers/").sub(/\.rb$/,".rbs")
    file = File.join(dir,rel)
    next unless File.file?(file)
    sig = File.read(file)
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      next unless sig.lines[1].start_with?("class ::#{owner} <") && Prism::StatementsNode === cls.body
      defs = cls.body.body.grep(Prism::DefNode).reject(&:receiver).to_h { [_1.name,_1] }
      defs.each_value do |fn|
        proof = MergeKeys.shape(fn,defs) or next
        proof[:record] = proof[:result]
        proof[:result] = "::Hash[(::Symbol | ::String), ::request_value]" unless ENV["PROBE_RECORD"]=="1"
        [[proof[:base],proof[:initial]],[fn.name,proof[:result]]].each do |name,type|
          next if ENV["BASE_ONLY"] && name==fn.name
          key = [owner,"instance",name.to_s]
          old = "  private def #{name}: () ?{ (?) -> untyped } -> untyped"
          next unless sig.lines.map(&:chomp).count(old)==1
          next if data["evidence"].any? { _1["key"]==key }
          fresh = old.sub(/untyped$/,type)
          sig = sig.sub(old,fresh)
          dst = File.join(out,rel)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,sig)
          edges = name==fn.name ? [{dispatch:[owner,"instance",proof[:base].to_s]}] : []
          data["evidence"] << {key:,before:old,after:fresh,boot:data["boot"],origin:{path:,proof:,edges:,
            assumes:"standard model_name.human returns String, plain Hash#merge, permit returns string keys; standard request parsers only. Withdraw on overrides, unexpected key transforms, non-string translations or dispatch change"}}
          p fresh
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
