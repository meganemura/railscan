# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "rbs"

module LiteralRecords
  module_function

  def strings(value)
    return [value.unescaped] if Prism::StringNode === value
    return unless Prism::OrNode === value && Prism::StringNode === value.right
    test = value.left
    return unless Prism::CallNode === test && test.name == :presence_in && !test.block &&
      test.arguments&.arguments&.one? && test.receiver
    list = test.arguments.arguments.first
    return unless Prism::ArrayNode === list && list.elements.all? { Prism::StringNode === _1 }
    read = test.receiver
    return unless Prism::CallNode === read && read.name == :[] && !read.block
    required = read.receiver
    return unless Prism::CallNode === required && required.name == :require && !required.block
    params = required.receiver
    return unless Prism::CallNode === params && !params.receiver && params.name == :params && !params.arguments && !params.block
    return unless [read,required].all? { _1.arguments&.arguments&.one? && Prism::SymbolNode === _1.arguments.arguments.first }
    (list.elements.map(&:unescaped) + [value.right.unescaped]).uniq
  end

  def derive(fn)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    hash = fn.body.body.first
    return unless Prism::HashNode === hash && hash.elements.any?
    fields = {}
    hash.elements.each do |e|
      return unless Prism::AssocNode === e && Prism::SymbolNode === e.key
      k = e.key.unescaped
      return unless /\A[a-z][a-z_0-9]*\z/.match?(k) && !fields.key?(k)
      values = strings(e.value)
      return unless values && values.all? { /\A[a-zA-Z0-9_ ]+\z/.match?(_1) }
      fields[k] = values
    end
    fields
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out = ARGV
  require File.expand_path(counter)
  data = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/controllers/")
    src = "#{root}/#{path}"
    raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
    tree = Prism.parse_file(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      ns = facts["namespaces"].select { _1["name"] == owner }
      next unless ns.one? && Prism::StatementsNode === cls.body
      defs = cls.body.body.grep(Prism::DefNode)
      defs.each do |fn|
        fields = LiteralRecords.derive(fn)
        next unless fields && defs.one? { _1.name == fn.name }
        key = [owner,"instance",fn.name.to_s]
        next unless ns.first["defined_methods"].one? { !_1["singleton"] && _1["name"] == key.last }
        next if data["evidence"].any? { _1["key"] == key }
        next unless base[key].one? && base[key].first.overloads.one?
        before = base[key].first.overloads.first.method_type.to_s
        next unless before.end_with?(" -> untyped")
        type = "{ "+fields.map { |k,vs| "#{k}: "+vs.map(&:dump).join(" | ") }.join(", ")+" }"
        after = before.delete_suffix("untyped")+type
        RBS::Parser.parse_method_type(after)
        origin = {path:,sha:,line:fn.location.start_line,fields:,assumes:"fresh record at normal exit; standard controller params and Rails presence_in, ordinary request values with standard equality and dispatch; no inference about input or subsequent mutation"}
        data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
        p [key,after]
      end
    end
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
