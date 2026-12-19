# frozen_string_literal: true
require "prism"
require "fileutils"
require "json"
require "digest"

module RestFlags
  module_function
  def infer(texts,owner,constant)
    name = constant.split("::").last
    calls, defs, writes = [], [], []
    texts.each do |path,text|
      next unless text.include?(name) || text.include?(owner)
      return unless path.end_with?(".rb")
      tree = Prism.parse(text)
      return unless tree.success?
      walk = lambda do |node,scope|
        case node
        when Prism::ClassNode, Prism::ModuleNode
          scope = scope + [node.constant_path.slice]
          if scope.join("::") == owner
            defs.concat(node.body.body.grep(Prism::DefNode).select { _1.name == :initialize })
          end
        when Prism::ConstantWriteNode
          if node.name.to_s == name
            return :reject unless (scope+[name]).join("::") == constant
            h = node.value
            return :reject unless Prism::HashNode === h && h.elements.any? && h.elements.all? { |a|
              Prism::AssocNode === a && Prism::SymbolNode === a.key &&
                [Prism::FalseNode,Prism::TrueNode].include?(a.value.class) }
            writes << [path,node.location.start_offset,h.slice]
          end
        when Prism::CallNode
          if node.receiver&.slice&.delete_prefix("::") == owner && node.name == :new
            args = node.arguments&.arguments.to_a
            return :reject unless args.size == 1 && Prism::ConstantPathNode === args.first &&
              args.first.slice.delete_prefix("::") == constant
            calls << [path,node.location.start_offset,node.location.end_offset]
          end
        end
        node.compact_child_nodes.each { |child| return :reject if walk.call(child,scope) == :reject }
        nil
      end
      return if walk.call(tree.value,[]) == :reject
      return if text.match?(/#{Regexp.escape(name)}\s*(?:\|\|=|&&=|\+=|\[|\.\w+!|\.store|\.update|\.replace|<<)/)
      return if text.match?(/::#{Regexp.escape(name)}\s*=(?!=)/)
    end
    return unless defs.one? && writes.one? && calls.any?
    fn = defs.first
    param = fn.parameters&.rest
    return unless !fn.receiver && param&.name && fn.parameters.compact_child_nodes == [param]
    return unless Prism::StatementsNode === fn.body && Prism::ForwardingSuperNode === fn.body.body.first
    [param.name.to_s,calls,writes]
  end
end

if $PROGRAM_NAME == __FILE__
  app,root,ledger,owner,constant,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src) == sha
    [path,src]
  end
  rest,calls,writes = RestFlags.infer(texts,owner,constant)
  raise "open" unless rest
  key = [owner,"instance","initialize"]
  raise if data["evidence"].any? { _1["key"] == key }
  sig = File.read(File.join(root,rel))
  old = "  def initialize: (*untyped #{rest}) ?{ (?) -> untyped } -> void"
  raise unless sig.lines.grep(/^class /).one? && sig.include?("class ::#{owner} < ") && sig.lines.map(&:chomp).count(old) == 1
  fresh = old.sub("*untyped","*::Hash[::Symbol, bool]")
  data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{
    constant:,writes:,calls:,edges:[],rule:"literal boolean flags passed as one positional element to forwarding rest",
    assumes:"closed direct constructor inventory, no inherited, implicit, reflective or external calls; ordinary lookup, stable constant and no mutation through aliases or library calls. Revoke on any such entry, mutation or source change."}}
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig.sub(old,fresh))
  File.write(out+".json",JSON.generate(data))
  p [fresh,calls,writes]
end
