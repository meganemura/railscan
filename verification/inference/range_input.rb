# frozen_string_literal: true
require_relative "memo_scope"

module RangeInput
  module_function
  API = <<~RBS
    interface _RangeSlice[out Result]
      def []: (::Range[::Integer]) -> Result
    end
  RBS
  def derive(fn)
    return unless fn.parameters&.requireds&.size==1 && fn.parameters.compact_child_nodes.size==1
    arg = fn.parameters.requireds.first
    return unless Prism::RequiredParameterNode === arg && Prism::StatementsNode === fn.body && fn.body.body.size==1
    string = fn.body.body.first
    return unless Prism::InterpolatedStringNode === string
    sites = []
    string.parts.each do |part|
      next if Prism::StringNode === part
      return unless Prism::EmbeddedStatementsNode === part && part.statements&.body&.size==1
      call = part.statements.body.first
      return unless Prism::CallNode === call && call.name==:[] && !call.block && !call.safe_navigation?
      return unless Prism::LocalVariableReadNode === call.receiver && call.receiver.name==arg.name
      return unless call.arguments&.arguments&.size==1
      range = call.arguments.arguments.first
      return unless Prism::RangeNode === range && Prism::IntegerNode === range.left && Prism::IntegerNode === range.right
      sites << [call.location.start_offset,range.slice]
    end
    {param:arg.name,sites:} unless sites.empty?
  end
end

if $PROGRAM_NAME==__FILE__
  root,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  data.fetch("sources").each do |path,sha|
    next unless path.start_with?("app/models/") && path.end_with?(".rb")
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    src = File.read(File.join(root,path))
    raise path unless Digest::SHA256.hexdigest(src)==sha
    tree = Prism.parse(src)
    next unless tree.success?
    sig = File.read(file)
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      next unless sig.lines[1].start_with?("class ::#{owner} <") && Prism::StatementsNode === cls.body
      cls.body.body.grep(Prism::SingletonClassNode).each do |sc|
        next unless Prism::SelfNode === sc.expression && Prism::StatementsNode === sc.body
        sc.body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
          proof = RangeInput.derive(fn) or next
          key = [owner,"singleton",fn.name.to_s]
          next if data["evidence"].any? { _1["key"]==key }
          old = "  def self.#{fn.name}: (untyped #{proof[:param]}) ?{ (?) -> untyped } -> ::String"
          next unless sig.lines.map(&:chomp).count(old)==1
          fresh = old.sub("(untyped ","[Result] (::_RangeSlice[Result] ")
          sig = sig.sub(old,fresh)
          dst = File.join(out,rel)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,sig)
          File.write(File.join(out,"range_slice.rbs"),RangeInput::API)
          data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,proof:,edges:[],
            assumes:"normal interpolation; structural obligation at each caller, including unobserved inputs. No nominal class or concrete slice result assumed. Withdraw on body or protocol change."}}
          p fresh
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
