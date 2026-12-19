# frozen_string_literal: true
require "fileutils"
require "digest"
require "json"
require "rbs"
require "prism"
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
root,out = ARGV
raise if File.exist?(out)
FileUtils.cp_r(root,out)
ledger = []
Dir["#{root}/sig/**/*.rbs"].each do |file|
  text = File.read(file)
  match = /^class (::[A-Z]\w*) < ::Data$/.match(text)
  next unless match
  name = match[1]
  klass = Object.const_get(name)
  next unless klass.superclass == Data && klass.subclasses.empty?
  next unless %i[initialize with].all? { klass.instance_method(_1).owner == Data && klass.instance_method(_1).source_location.nil? }
  next unless %i[new [] members].all? { klass.method(_1).owner == klass.singleton_class && klass.method(_1).source_location.nil? }
  fields = klass.members
  next if fields.empty? || (fields.length > 6 && ENV["SPARSE"] != "1")
  next unless fields.all? { _1.to_s.match?(/\A[a-z_]\w*\z/) && klass.instance_method(_1).owner == klass && klass.instance_method(_1).source_location.nil? }
  path,line = Object.const_source_location(name.delete_prefix("::"))
  next unless path&.start_with?("#{Rails.root}/app/")
  source = File.read(path)
  stmt = Prism.parse(source).value.statements.body.find { _1.location.start_line == line }
  next unless Prism::ConstantWriteNode === stmt && "::#{stmt.name}" == name
  factory = stmt.value
  next unless Prism::CallNode === factory && factory.name == :define && factory.receiver.slice == "Data" && !factory.block
  next unless factory.arguments.arguments.map { Prism::SymbolNode === _1 && _1.unescaped.to_sym } == fields
  if ENV["SPARSE"] == "1"
    ledger << {name:,fields:,line:,source:path.delete_prefix("#{Rails.root}/"),sha:Digest::SHA256.hexdigest(source),
      original:text,declaration:stmt.slice,subsets:0}
    next
  end
  indexes = fields.each_index.to_a
  types = indexes.map { "T#{_1}" }
  vars = indexes.map { "X#{_1}" }
  formals = "[#{vars.join(', ')}]"
  generated = text.sub("class #{name} <", "class #{name}[#{types.join(', ')}] <")
  fields.each_with_index do |field,i|
    raise unless generated.sub!("def #{field}: () ?{ (?) -> untyped } -> untyped","def #{field}: () ?{ (?) -> untyped } -> #{types[i]}")
  end
  [false,true].each do |kw|
    signature = ->(ts) { indexes.map { |i| kw ? "#{fields[i]}: #{ts[i]}" : "#{ts[i]} #{fields[i]}" }.join(", ") }
    old = "(#{signature.call(fields.map { 'untyped' })}) ?{ (?) -> untyped } -> instance"
    raise unless generated.scan(old).size == 2
    generated.gsub!(old,"#{formals} (#{signature.call(vars)}) ?{ (?) -> untyped } -> #{name}#{formals}")
  end
  # Core Data#with returns self nominally, but replaced members need fresh parameters.
  clauses = ["() -> self"]
  indexes.size.times do |j|
    indexes.combination(j+1) do |subset|
      xs = subset.map { vars[_1] }.join(", ")
      args = subset.map { "#{fields[_1]}: #{vars[_1]}" }.join(", ")
      result = indexes.map { subset.include?(_1) ? vars[_1] : types[_1] }.join(", ")
      clauses << "[#{xs}] (#{args}) -> #{name}[#{result}]"
    end
  end
  raise unless generated.sub!(/^end\s*\z/,"  def with: #{clauses.join("\n          | ")}\nend\n")
  RBS::Parser.parse_signature(generated)
  File.write(file.sub(root,out),generated)
  ledger << {name:,fields:,line:,source:path.delete_prefix("#{Rails.root}/"),sha:Digest::SHA256.hexdigest(source),
    original:text,generated:,declaration:stmt.slice,subsets:clauses.size}
end
File.write("#{out}/data.json",JSON.pretty_generate({ledger:,verified:false,
  assumes:"ordinary native immutable Data.define without subclasses, overrides or changed fields; literal keyword subsets and normal completion; no erased polymorphic use via external ancestors",
  revoke:"regenerate from origin on changes to inheritance, members, constructor, with, or upstream facts"}))
p ledger.map { _1.values_at(:name,:fields,:subsets) }
