# frozen_string_literal: true
require_relative "json_array_exit"
require "fileutils"

module DocumentFlow
  module_function

  def links(methods,model,field)
    rows = methods.filter_map do |fn|
      next unless Prism::StatementsNode === fn.body && fn.body.body.size==3
      split,join,last = fn.body.body
      next unless Prism::MultiWriteNode === split && split.lefts.size==2 && split.rights.empty? && !split.rest
      next unless split.lefts.all? { Prism::LocalVariableTargetNode === _1 }
      x,y = split.lefts.map(&:name)
      next unless Prism::LocalVariableReadNode === split.value && fn.parameters&.requireds&.first&.name==split.value.name
      next unless Prism::LocalVariableWriteNode === join && Prism::OrNode === join.value
      a,b = join.value.left,join.value.right
      next unless Prism::CallNode === a && a.slice=="#{a.name}(#{x})" && b.slice==y.to_s
      parser = methods.find { _1.name==a.name }
      next unless parser && JsonArrayExit.match(parser)
      next unless Prism::CallNode === last && last.name==:freeze
      call = last.receiver
      next unless Prism::CallNode === call && call.name==:new && call.arguments&.arguments&.size==3 && !call.block
      src,entries,build = call.arguments.arguments
      next unless src.slice==split.value.slice && entries.slice==join.name.to_s && Prism::CallNode === build &&
        build.slice=="#{build.name}(#{join.name})"
      builder = methods.find { _1.name==build.name }
      next unless builder && Prism::StatementsNode === builder.body && builder.body.body.one?
      input = builder.parameters.requireds.first.name
      body = builder.body.slice
      match = body.match(/\AArray\(#{input}\)\.filter_map \{ \|(\w+)\| (\w+)\(\1\) \}\.map \{ \|(\w+)\| new\(\*\*\3\) \}\.freeze\z/)
      next unless match
      normalize = methods.find { _1.name.to_s==match[2] }
      next unless normalize
      names = [fn,builder,normalize].map(&:name)
      next unless names.uniq.size==3
      source = methods.select do |m|
        next unless Prism::StatementsNode === m.body
        first = m.body.body.first
        next unless Prism::LocalVariableWriteNode === first && first.value.slice.match?(/\A\[ ENV\["\w+"\]\.presence, #{Regexp.escape(model)}\.first&\.#{field} \]\z/)
        m.body.body.drop(1).any? { _1.slice.match?(/= #{fn.name}\(#{first.name}\) unless /) } &&
          m.body.body.drop(1).none? { _1.breadth_first_search { |n| Prism::LocalVariableWriteNode === n && n.name==first.name } }
      end
      next unless source.one?
      [source.first,parser,fn,builder,normalize]
    end
    rows.first if rows.one?
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,path,rel,model_path,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = [path,model_path].map do |p|
    text = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(text)==data["sources"][p]
    tree = Prism.parse(text)
    raise unless tree.success?
    tree.value.statements.body.first
  end
  mod,model = texts
  owner = mod.constant_path.slice
  fields = model.body.body.map(&:slice).filter_map { _1[/\Aserialize :(\w+), coder: JSON\z/,1] }
  raise unless fields.one?
  methods = mod.body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression }
    .flat_map { _1.body.body.grep(Prism::DefNode) }.reject(&:receiver)
  raise unless methods.map(&:name).uniq.size==methods.size
  source,parser,*targets = DocumentFlow.links(methods,model.constant_path.slice,fields.first)
  raise unless source
  sig = File.read(File.join(dir,rel))
  raise unless sig.include?("class ::#{owner}\n") && sig.lines.any? { _1.include?("def self.#{parser.name}:") && _1.end_with?(" -> (::Array[::document_value] | nil)\n") }
  nodes = [mod]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  targets.each_with_index do |fn,i|
    sites = nodes.grep(Prism::CallNode).select { _1.name==fn.name }
    raise unless sites.one?
    arg = fn.parameters.requireds.first.name
    key = [owner,"singleton",fn.name.to_s]
    old = sig.lines.grep(/^  private def self\.#{fn.name}: \(untyped #{arg}\) /)
    raise unless old.one?
    next if ENV.fetch("HOLD","0").split(",").include?(i.to_s)
    type = i.zero? ? (ENV["EXACT_PAIR"] ? "[::String?, ::document_value]" : "::Array[::document_value]") : "::document_value"
    fresh = old.first.sub("(untyped ","(#{type} ")
    row = data["evidence"].find { _1["key"]==key }
    unless row
      row = {"key"=>key,"boot"=>data["boot"],"before"=>old.first.chomp,"after"=>old.first.chomp,"origin"=>{}}
      data["evidence"] << row
    end
    raise unless old.first.rstrip.end_with?(row["after"].rstrip)
    row["after"] = row["after"].sub("(untyped ","(#{type} ")
    row["origin"]["document_flow"] = {path:,model_path:,fields:,site:sites.first.location.start_offset,
      tuple:"[::String?, ::document_value]",chain:[source,parser,*targets].map(&:name),assumes:"closed private dispatch, persisted JSON coder on fresh first, no dirty cached records or tuple mutation, standard ENV and JSON primitives. Kernel.Array(nil) empty, Hash yields key/value arrays also in document domain. Revoke on writer, coder, call, alias or conversion changes."}
    sig = sig.sub(old.first,fresh)
    puts fresh
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
