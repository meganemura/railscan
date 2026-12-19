# frozen_string_literal: true

# The extra declarations model lookup contexts for the checker. Synthetic
# names are not runtime classes and MUST NOT be used for renaming.
require "fileutils"
require File.expand_path("verification/derive/inventory")
root,source,out = ARGV
raise if File.exist?(out)
facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
rows = Inventory.measure(root,source)
index = Inventory.index(source)
FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
notes = []
stubs = []
proof = []
models = facts["models"].map { _1["name"] }
rows.each do |r|
  owner,kind,method = r[:key]
  next unless kind == :instance
  if method == :full_messages && r[:body] == "super.uniq"
    base = index[["::ActiveModel::Errors",:instance,method]]
    next unless base&.one?
    text = File.read("#{source}/#{base.first.first}")
    next unless text.lines.any? { _1.strip == "prepend #{owner}" }
    # A private checker projection for the next implementation reached by
    # super. Its only member is the actual API required by this call.
    name = "::ConditionalNext#{stubs.size}"
    stubs << "module #{name}\n  def full_messages: () -> ::Array[::String]\nend\n"
    file = "#{dest}/#{r[:file]}"
    orig = File.read(file)
    head = "module #{owner}"
    raise unless orig.lines.count { _1.chomp == head } == 1
    File.write(file,orig.sub(head,"#{head}\n  include #{name}"))
    proof << {kind:"super",owner:,method:,name:,sha:r[:sha],source:Digest::SHA256.hexdigest(text),
              requires:"only ActiveModel::Errors host, next full_messages returns Array[String]"}
  end
end
rows.group_by { _1[:path] }.each do |path,local|
  program = Prism.parse_file("#{root}/#{path}").value
  program.statements.body.each do |outer|
    next unless outer.is_a?(Prism::ModuleNode) || outer.is_a?(Prism::ClassNode)
    next unless outer.body.is_a?(Prism::StatementsNode)
    owner = outer.constant_path.slice
    outer.body.body.grep(Prism::CallNode).each do |call|
      next if call.receiver || !call.block.is_a?(Prism::BlockNode)
      next unless call.block.opening == "do" && call.block.body.is_a?(Prism::StatementsNode)
      defs = call.block.body.body
      next unless defs.any? && defs.all? { _1.is_a?(Prism::DefNode) && !_1.receiver }
      body = defs.map { |d| local.find { _1[:site][1] == d.location.start_offset } }
      next unless body.all? && body.all? { _1[:member] }
      case call.name
      when :scope
        key = call.arguments&.arguments&.first
        next unless key.is_a?(Prism::SymbolNode)
        model = facts["models"].find { _1["name"] == owner }
        next unless model && model.fetch("scopes").include?(key.unescaped)
        role = "::#{owner}::_Scope_#{key.unescaped}"
        next unless body.all? { _1[:key].first == role }
        receiver = "::#{owner}::ActiveRecord_Relation"
        entry = index[["::#{owner}",:singleton,key.unescaped.to_sym]]
        next unless entry&.one? && [role,receiver].all? { entry.first.last.location.source.include?(_1) }
        name = "::ConditionalScope#{stubs.size}"
        stubs << "module #{name} : #{receiver}\n" + body.map { "  #{_1.fetch(:decl)}\n" }.join + "end\n"
        proof << {kind:"scope extension",role:,receiver:,name:,requires:"normal scope calls extend the model relation"}
      when :class_methods
        next unless body.all? { _1[:body].to_s == "model_name.human" }
        ns = facts["namespaces"].find { _1["name"] == owner }
        next unless ns && ns["extends"].include?("ActiveSupport::Concern")
        role = "#{owner}::ClassMethods"
        hosts = facts["namespaces"].select { _1["extends"].include?(role) }.map { _1["name"] }
        next if hosts.empty? || !(hosts-models).empty?
        name = "::#{role}"
        next unless body.all? { _1[:key].first == name }
        file = "#{dest}/#{body.first[:file]}"
        orig = File.read(file)
        next unless orig.lines.count { _1.chomp == "module #{name}" } == 1
        File.write(file,orig.sub("module #{name}","module #{name} : ::ActiveModel::Naming"))
        entry = index.fetch(["::ActiveModel::Naming",:instance,:model_name]).first
        file = "#{dest}/#{entry.first}"
        loc = entry.last.overloads.first.method_type.type.return_type.location
        text = File.read(file)
        if text[loc.start_pos...loc.end_pos] == "untyped"
          text[loc.start_pos...loc.end_pos] = "::ActiveModel::Name"
          File.write(file,text)
        end
        proof << {kind:"concern extension",name:,hosts:,requires:"all consumers extend this module and use ActiveModel::Naming"}
      else
        next
      end
      notes << {path:,sha:body.first[:sha],line:call.block.opening_loc.start_line,owner:name,methods:body.map { _1[:key] }}
    end
  end
end
File.open("#{dest}/conditional_contexts.rbs","wx") { _1.write(stubs.join) }
raise unless Inventory.measure(root,dest).map { _1[:typed] } == rows.map { _1[:typed] }
File.write("#{out}/contexts.json",JSON.pretty_generate({notes:,proof:,verified:false,
  revoke:"discard on change to receivers, source, signatures, dispatch or boot"}))
p notes
