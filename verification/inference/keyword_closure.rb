# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"

module KeywordClosure
  module_function
  # Unknown provenance travels along the same edges as values, even around cycles.
  def solve(rows)
    state = rows.transform_values { |r| [r[:values].uniq,r[:blocked].uniq] }
    loop do
      joined = rows.to_h do |name,row|
        v,b = state.fetch(name)
        row[:from].each do |src|
          vv,bb = state.fetch(src)
          v = v | vv
          b = b | bb
        end
        [name,[v,b]]
      end
      return joined if state==joined
      state = joined
    end
  end

  def literal(node)
    return "::Symbol" if Prism::SymbolNode === node
    return "::Array[::Symbol]" if Prism::ArrayNode === node && node.elements.any? && node.elements.all? { Prism::SymbolNode === _1 }
  end

  def collect(texts,path,pairs,owner,names)
    rows = names.to_h { |name,param| [name,{values:[],blocked:[],from:[],sites:[],param:}] }
    texts.each do |file,src|
      next unless names.keys.any? { src.include?(_1) }
      tree = Prism.parse(src)
      raise file unless file.end_with?(".rb") && tree.success?
      tree.value.breadth_first_search do |n|
        name = n.name.to_s if n.respond_to?(:name)
        row = rows[name]
        if row && Prism::CallNode === n
          loc = [file,n.location.start_offset,n.location.end_offset,name]
          row[:sites] << loc
          a,b = pairs[loc]
          args = n.arguments&.arguments || []
          ok = !n.receiver && !n.block && !n.safe_navigation?
          if ok && [a,b].all? { |r| r && r["kind"]=="typed" && r["method_decls"]==["#{owner}##{name}"] }
            if args.one? && Prism::KeywordHashNode === args.first
              args.first.elements.each do |item|
                t = literal(item.value) if Prism::AssocNode === item && Prism::SymbolNode === item.key
                t ? row[:values] << [item.key.unescaped,t,loc] : row[:blocked] << loc
              end
            elsif !args.empty?
              row[:blocked] << loc
            end
          elsif ok && file==path && a && b && [a,b].all? { |r| !r["method_decls"] } &&
              args.one? && Prism::KeywordHashNode === args.first && args.first.elements.one? &&
              Prism::AssocSplatNode === (splat=args.first.elements.first) && Prism::LocalVariableReadNode === splat.value
            # Conditional same-host lookup. Only the very first statement may
            # forward an incoming map (no prior local mutation).
            fn = tree.value.breadth_first_search { |d| Prism::DefNode === d && Prism::StatementsNode === d.body && d.body.body.first.equal?(n) }
            src_name = fn&.name.to_s
            if fn && !fn.receiver && names[src_name]==splat.value.name.to_s &&
                fn.parameters&.compact_child_nodes&.one? && fn.parameters.keyword_rest&.name==splat.value.name
              row[:from] << src_name
            else
              row[:blocked] << loc
            end
          else
            row[:blocked] << loc
          end
        elsif Prism::SymbolNode === n && rows.key?(n.unescaped)
          rows[n.unescaped][:blocked] << [file,n.location.start_offset,"symbol"]
        end
        false
      end
    end
    rows
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,alignment,path,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data["sources"].to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  pairs = {}
  JSON.parse(File.read(alignment)).each do |r|
    next unless data["sources"][r["path"]]==r["sha"]
    r["pairs"].each do |k,a,b|
      key = [r["path"],*k]
      raise "duplicate" if pairs.key?(key)
      pairs[key] = [a,b]
    end
  end
  sig = File.read(File.join(dir,rel))
  decls = RBS::Parser.parse_signature(sig).last
  raise unless decls.one?
  owner = decls.first.name.to_s
  names = sig.scan(/^  def (\w+): \(\*\*untyped (\w+)\)/).to_h
  rows = KeywordClosure.collect(texts,path,pairs,owner,names)
  if ENV["EXTERNAL"]
    rows.fetch(ENV["EXTERNAL"])[:blocked] << "external"
  end
  result = KeywordClosure.solve(rows)
  result.each do |name,(v,b)|
    p [name,v.size,b.size,rows[name][:from]]
    next unless v.any? && b.empty?
    ts = v.map { _1[1] }.uniq.sort.reverse
    type = ts.one? ? ts.first : "("+ts.join(" | ")+")"
    key = [owner.delete_prefix("::"),"instance",name]
    next if data["evidence"].any? { _1["key"]==key }
    old = sig.lines.map(&:chomp).find { _1.start_with?("  def #{name}: ") }
    fresh = old.sub("**untyped ","**#{type} ")
    sig = sig.sub(old) { fresh }
    data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{key_values:v,graph:rows,
      assumes:"closed class macro entries, same Concern host for first-statement splat, no override, reflection or mutation. Rebuild on source, input or lookup change."}}
  end
  RBS::Parser.parse_signature(sig)
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
