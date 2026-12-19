# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")

app,contexts,factory,out = ARGV
Dir.mkdir(out)
source = "#{contexts}/sig"
proof = JSON.parse(File.read(factory)).fetch("proof")
rows = Inventory.measure(app,source)
index = Inventory.index(source)
patches = Hash.new { |h,k| h[k] = [] }
ledger = []
proof.each do |entry|
  slot = entry.fetch("v")
  owner,field,arg,prior = slot.values_at("owner","slot","arg","type")
  init = rows.select { _1[:key] == [owner,:instance,:initialize] }
  raise unless init.one? && init.first[:sha] == slot["source"] && init.first[:decl] == slot["upstream"]
  original = init.first
  path = original.fetch(:file)
  fn = original.fetch(:member).overloads.first.method_type.type
  parameter = fn.required_positionals.select { _1.name.to_s == arg }
  raise unless parameter.one? && parameter.first.type.to_s == prior
  declarations = RBS::Parser.parse_signature(File.read("#{source}/#{path}")).last
  ns = declarations.select { _1.respond_to?(:name) && _1.name.to_s == owner }
  raise unless ns.one?
  fields = ns.first.members.grep(RBS::AST::Members::InstanceVariable).select { _1.name.to_s == field }
  raise unless fields.one? && fields.first.type.to_s == prior
  readers = index[[owner,:instance,entry.fetch("reader").to_sym]]
  raise unless readers.one? && readers.first.first == path
  ret = readers.first.last.overloads.first.method_type.type.return_type
  operation = entry.fetch("answer")
  raise unless ret.to_s.delete("()") == operation.delete("()")
  # Same nominal base does not establish exact class identity for a guard.
  sites = []
  rows.select { _1[:key].first == owner }.each do |row|
    row[:node].breadth_first_search do |node|
      if Prism::CallNode === node && node.name == :instance_of? && node.arguments&.arguments&.one? &&
          node.arguments.arguments.first.slice == entry["reader"]
        sites << [row[:path],row[:sha],node.location.start_line,node.location.start_offset,node.slice]
      end
      false
    end
  end
  next if sites.empty?
  patches[path] << [:identity,ret.location,prior]
  [fields.first.type,parameter.first.type].each { patches[path] << [:operation,_1.location,operation] }
  ledger << {entry:,sites:,operation:,prior:,old_reader:ret.location.source,
             guard:"instance_of? may be false for a different subclass of the same base"}
end
%i[identity operation].each do |variant|
  target = "#{out}/#{variant}"
  FileUtils.mkdir_p(target)
  FileUtils.cp("#{contexts}/contexts.json",target)
  FileUtils.cp_r(source,"#{target}/sig")
  patches.each do |file,entries|
    text = File.read("#{source}/#{file}")
    entries.select { _1.first == variant }.sort_by { _1[1].start_pos }.reverse_each do |_,loc,value|
      raise unless text[loc.start_pos...loc.end_pos] == loc.source
      text[loc.start_pos...loc.end_pos] = value
    end
    RBS::Parser.parse_signature(text)
    File.write("#{target}/sig/#{file}",text)
  end
end
File.write("#{out}/transport.json",JSON.pretty_generate({verified:false,ledger:,
  requires:"unchanged class object's unary constructor and ancestry, every producer including external conforms to the operation, stable initialized field, reader and guard"}))
p ledger.map { _1.values_at(:operation,:sites) }
