# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require "digest"
require "json"
source = <<~APP
  class LineItem
    def self.batched(ids)
      records = {}
      LineItem.where(id: ids).find_each do |row|
        records[row.id] = {amount: row.quantity, code: row.sku}
      end
      records
    end
    def self.indexed(ids)
      if ids.empty?
        {}
      else
        rows = where(id: ids)
        rows.each_with_object({}) do |row,out|
          out[row.id] = {amount: row.quantity, code: row.sku}
        end
      end
    end
    def self.selected(ids)
      return {} if ids.empty?
      rows = where(id: ids).select(:id,:quantity,:sku)
      rows.each_with_object({}) do |row,out|
        out[row.id] = {amount: row.quantity, code: row.sku}
      end
    end
    def self.first_row = batched([1])[1]
    def self.second_row = indexed([2])[2]
    def self.third_row = selected([3])[3]
    def self.first_code = first_row&.fetch(:code)
    def self.second_amount = second_row&.fetch(:amount)
    def self.third_pair = third_row&.values_at(:amount,:code)
  end
  #{ENV["TUPLE_CASE"] ? "class LineItem\n  def self.first_component = third_pair&.first\n  def self.last_component = third_pair&.last\n  def self.next_number = first_component&.succ\n  def self.code_length = last_component&.length\nend" : ""}
  #{ENV["CACHE_CASE"] ? File.read(File.join(__dir__,"batch_cache.txt")) : ""}
APP
source << File.read(File.join(__dir__,"batch_sparse.txt")) if ENV["SPARSE_CASE"]
source << File.read(File.join(__dir__,"batch_multi.txt")) if ENV["MULTI_CASE"]
source << File.read(File.join(__dir__,"batch_relation.txt")) if ENV["RELATION_CASE"]
source << File.read(File.join(__dir__,"batch_guarded.txt")) if ENV["GUARDED_CASE"]
source << File.read(File.join(__dir__,"batch_predicates.txt")) if ENV["PREDICATE_CASE"]
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/line_item.rb"
  file = File.join(root,path)
  File.open(file,"a") { _1.puts source }
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  source = File.read(file)
  rbs = File.join(root,"sig/sigfactory/line_item.rbs")
  raw = File.read(rbs)
  facts = File.join(root,".sigfactory/facts.json")
  boot = Digest::SHA256.file(facts).hexdigest
  model = JSON.parse(File.read(facts)).fetch("models").find { _1["name"] == "LineItem" }
  snapshot = lambda do |text|
    File.write(rbs,text)
    project = Shop.project(root)
    project.returning_nil(true)
    {results:project.results([path]).map(&:to_h),calls:project.calls([path]).map(&:to_h),
     diagnostics:project.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:project.failed.keys}
  end
  before = snapshot.call(raw)
  puts JSON.generate(source:,model:,boot:,raw:,before:)
  next if ENV["MULTI_CASE"] || ENV["RELATION_CASE"] || ENV["GUARDED_CASE"] || ENV["PREDICATE_CASE"]
  if ENV["SPARSE_CASE"]
    require_relative "batch_projection"
    schema = File.read(File.join(root,"db/schema.rb"))
    results = %w[sku quantity].map do |column|
      sparse = model.merge("attributes"=>model.fetch("attributes").reject { _1.fetch("name") == column })
      args = [schema,"line_items",sparse,boot,before[:calls],boot]
      hypotheses = BatchProjection.analyze(source,*args)
      raise unless hypotheses.size == 3 && hypotheses.all? { _1[:fields].size == 1 }
      raise if BatchReplay.check(source,*args).any? { _1[:conditional] }
      input = raw.dup
      proofs = {}
      [:first_code,:second_amount].each do |name|
        edge = BatchProjection.fetch(source,name,schema,"line_items",sparse,before[:calls],boot,boot) or next
        proofs[name] = edge
        input.sub!(/(def self\.#{name}: .* -> )untyped$/) { $1+edge[:result] } or raise
      end
      raise unless proofs.one?
      {column:,proofs:,input:,after:snapshot.call(input)}
    end
    puts JSON.generate(results:)
    next
  end
  require_relative "batch_fold"
  proof = {}
  candidate = raw.dup
  methods = Prism.parse(source).value.statements.body.find { _1.respond_to?(:name) && _1.name == :LineItem && _1.body.body.grep(Prism::DefNode).any? { |m| m.name == :batched } }.body.body.grep(Prism::DefNode)
  methods.each do |fn|
    fact = BatchFold.derive(fn,model,before[:calls],boot) or next
    proof[fn.name] = fact
    candidate.sub!(/(def self\.#{fn.name}: .* -> )::Hash\[untyped, untyped\]$/) { $1+fact[:result] } or raise
  end
  raise unless proof.size == 3
  after = snapshot.call(candidate)
  puts JSON.generate(proof:,candidate:,after:)
  raise unless after[:failed].empty?
  lookups = {}
  next_rbs = candidate.dup
  methods.each do |fn|
    edge = BatchFold.lookup(fn,"LineItem",proof,after[:calls]) or next
    lookups[fn.name] = edge
    next_rbs.sub!(/(def self\.#{fn.name}: .* -> )untyped$/) { $1+edge[:result] } or raise
  end
  raise lookups.inspect unless lookups.size == 3
  second = snapshot.call(next_rbs)
  puts JSON.generate(lookups:,next_rbs:,second:)
  raise unless second[:failed].empty?
  if ENV["CACHE_CASE"]
    require_relative "batch_cache"
    klass = Prism.parse(source).value.statements.body.last
    cache = BatchCache.derive(klass,:@items,proof,second[:calls]) or raise
    files = Dir.glob(File.join(root,"sig/sigfactory/**/*.rbs")).select { File.read(_1).include?("class ::OrderCache") }
    raise files.inspect unless files.one?
    original = File.read(files.first)
    puts JSON.generate(cache:,original:)
    text = original.sub(/@items: .*$/,"@items: #{cache[:type]}")
    raise if original == text
    File.write(files.first,text)
    third = snapshot.call(next_rbs)
    puts JSON.generate(third:)
    fn = klass.body.body.find { _1.name == :entry }
    result = BatchCache.entry(klass,fn,cache,methods,model,boot,before[:calls],third[:calls]) or raise
    text.sub!(/(def entry: .* -> )untyped$/) { $1+result[:result] } or raise
    File.write(files.first,text)
    fourth = snapshot.call(next_rbs)
    puts JSON.generate(result:,text:,fourth:)
  end
  if ENV["CONTEXT_CASE"]
    require_relative "batch_context"
    contexts = methods.filter_map { BatchContext.specialize(_1,methods,model,boot,before[:calls]) }
    raise unless contexts.size == 3
    local = next_rbs.dup
    contexts.each do |ctx|
      local.sub!("def self.#{ctx[:callee]}: (untyped #{ctx[:formal]})","def self.#{ctx[:callee]}: (#{ctx[:type]} #{ctx[:formal]})") or raise
    end
    # Temporary checker input only. Discard all results outside each body.
    scoped = snapshot.call(local)
    puts JSON.generate(contexts:,scoped:)
  end
  if ENV["TUPLE_CASE"]
    require_relative "batch_tuple"
    fn = methods.find { _1.name == :third_pair }
    tuple = BatchTuple.derive(fn,"LineItem",lookups,second[:calls],boot) or raise
    specialized = next_rbs.sub(/(def self\.third_pair: .* -> )untyped$/) { $1+tuple[:result] }
    refined = snapshot.call(specialized)
    puts JSON.generate(tuple:,specialized:,refined:)
    components = {}
    derived = next_rbs.dup
    Prism.parse(source).value.statements.body.last.body.body.grep(Prism::DefNode).each do |method|
      part = BatchTuple.component(method,fn,tuple,"LineItem",second[:calls]) or next
      components[method.name] = part
      derived.sub!(/(def self\.#{method.name}: .* -> )untyped$/) { $1+part[:result] } or raise
    end
    raise unless components.size == 2
    projected = snapshot.call(derived)
    puts JSON.generate(components:,derived:,projected:)
  end
end
