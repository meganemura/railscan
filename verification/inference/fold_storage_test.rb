# frozen_string_literal: true
require_relative "fold_storage"
require "tmpdir"
require_relative "fold_targets"
require_relative "fold_input"
require_relative "fold_exit"

src = <<~SOURCE
  class LineItem
    def self.details(ids)
      return {} if ids.empty?
      rows = where(id: ids).select(:id, :quantity, :sku)
      rows.each_with_object({}) { |entry, memo| memo[entry.id] = {count: entry.quantity, code: entry.sku} }
    end
  end
  class DetailIndex
    def initialize(ids)
      if ids.nil?
        @details = {}
      else
        @details = LineItem.details(ids)
      end
    end
    def count_for(id) = @details[id]&.fetch(:count)
    def code_for(id) = @details[id]&.fetch(:code)
    def lookup(id)
      @details[id]
    end
  end
SOURCE
facts = Rails.root.join(".sigfactory/facts.json")
model = JSON.parse(facts.read)["models"].find { _1["name"] == "LineItem" }
# Isolate nonempty rows from the original synthetic app database.
original = ActiveRecord::Base.connection
raise unless original.adapter_name == "SQLite"
schema = original.select_value("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'line_items'")
ActiveRecord::Base.establish_connection(adapter:"sqlite3", database:":memory:")
db = ActiveRecord::Base.connection
raise unless db.select_one("PRAGMA database_list").fetch("file") == ""
db.execute("CREATE TABLE orders(id INTEGER PRIMARY KEY)")
db.execute("INSERT INTO orders VALUES (1)")
db.execute(schema)
db.execute("INSERT INTO line_items VALUES (7, 1, 'SKU', 4, 100, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
klass = LineItem
raise if klass.default_scopes? || klass.respond_to?(:details)
Dir.mktmpdir do |dir|
  path = "app/index.rb"
  Dir.mkdir("#{dir}/app")
  file = "#{dir}/#{path}"
  factory = "app/line_item.rb"
  split = lambda do |source|
    a,b = source.split(/(?=^class DetailIndex)/)
    File.write("#{dir}/#{factory}",a)
    File.write(file,b)
    [a,b].map { Prism.parse(_1).value.statements.body.first.body.body }
  end
  split.call(src)
  load "#{dir}/#{factory}"
  load file
  klass.define_attribute_methods
  relation = klass.where(id: []).select(:id,:quantity,:sku)
  owners = {saved:true,where:klass.method(:where).owner.name,select:relation.method(:select).owner.name,
    fold:"#{relation.method(:each_with_object).owner.name}#each_with_object",
    definition:klass.method(:details).source_location.then { |f,l| [f.delete_prefix("#{dir}/"),l] },
    factory:klass.method(:details).owner == klass.singleton_class ? klass.name : nil,
    readers:%w[id quantity sku].to_h { [_1,klass.instance_method(_1).owner.name] }}
  key = ["::LineItem",true,"details"]
  ledger = {"methods"=>[{"cause"=>"definition missing","key"=>key}]}
  solve = lambda do |s=src,obs=owners,variant=nil|
    (method,),(init,) = split.call(s)
    files = [path,factory].to_h { [_1,Digest::SHA256.file("#{dir}/#{_1}").hexdigest] }
    targets = FoldTargets.index(dir,ledger,{"inputs"=>{"files"=>files}})
    case variant
    when :duplicate then targets[key] *= 2
    when :stale then targets[key].first[:sha] = "old"
    when :shift then targets[key].first[:byte] += 1
    when :missing then targets.clear
    end
    FoldStorage.solve(dir,path,init,:@details,method,model,obs,targets:)
  end
  [:duplicate,:stale,:shift,:missing].each { raise if solve.call(src,owners,_1) }
  proof = solve.call
  raise unless proof.fetch(:post_init) == "::Hash[::Integer, { count: ::Integer, code: ::String }]"
  raise unless [nil,[],[-1]].all? { DetailIndex.new(_1).lookup(-1).nil? }
  index = DetailIndex.new([7])
  raise unless index.lookup(7) == {count:4,code:"SKU"} && index.lookup(8).nil?
  raise if solve.call(src.sub("def lookup(id)", "def lookup(id); @details = nil"))
  raise if solve.call(src.sub("@details = {}", "nil"))
  raise if solve.call(src.sub(":quantity, :sku", ":quantity"))
  raise if solve.call(src,owners.merge(readers:owners[:readers].merge("sku"=>"Override")))
  raise if solve.call(src,owners.merge(factory:nil))
  raise if solve.call(src,owners.merge(definition:[path,99]))
  raise if solve.call(src.sub("return {}", "return nil"))
  _,count,code,reader = split.call(src).last
  raise unless [index.count_for(7),index.code_for(7),index.count_for(8),index.code_for(8)] == [4,"SKU",nil,nil]
  projected = [count,code].map { FoldStorage.project(proof,_1) }
  raise unless projected.map { _1.fetch(:result) } == ["::Integer?","::String?"]
  [":unknown",":count, 0"].each do |args|
    other = Prism.parse(count.slice.sub(":count",args)).value.statements.body.first
    raise if FoldStorage.project(proof,other)
  end
  result = FoldStorage.lookup(proof,reader)
  raise unless result.fetch(:result) == "{ count: ::Integer, code: ::String }?"
  raise if FoldStorage.lookup(nil,reader)
  source = File.read(Gem.loaded_specs.fetch("rbs").full_gem_path+"/core/hash.rbs")
  contract = FoldInput.contract(source)
  raise unless contract && !FoldInput.contract(source.gsub("(_Key key) -> V","(K key) -> V"))
  signatures = [count,code,reader].map { FoldInput.derive(proof,_1,contract).fetch(:signature) }
  ["7",nil,:seven].each do |key|
    raise unless [index.lookup(key),index.count_for(key),index.code_for(key)].all?(&:nil?)
  end
  raise if FoldInput.derive(proof,count,nil)
  (method,),(init,) = split.call(src)
  rbs = File.read(ENV.fetch("FOLD_MODEL","../scarp-after/4/sig/line_item.rbs"))
  forward = FoldInput.forwarded(proof,method,init,rbs)
  raise unless forward.fetch(:constructor) == forward.fetch(:factory)+"?"
  raise if FoldInput.forwarded(proof,method,init,rbs.gsub("?id:", "?other:"))
  raise unless DetailIndex.new("7").count_for(7) == 4
  exit_fact = FoldExit.derive(proof,init)
  raise unless exit_fact.fetch(:normal) == proof.fetch(:post_init)
  [nil,[],[7]].each do |ids|
    obj = DetailIndex.allocate
    raw = obj.send(:initialize,ids)
    raise unless raw.is_a?(Hash) && raw.equal?(obj.instance_variable_get(:@details))
    raise unless DetailIndex.new(ids).instance_of?(DetailIndex)
  end
  changed = src.sub("@details = {}", "@details = {}; nil")
  alternate = solve.call(changed)
  raise unless alternate && !FoldExit.derive(alternate,split.call(changed).last.first)
  split.call(src)
  dirty = LineItem.where(id:7).select(:id,:quantity,:sku).first!
  dirty.sku = nil
  raise unless dirty.persisted? && dirty.sku.nil? && dirty.changed?
  raise unless proof[:term][:dependencies].map(&:last) == %w[id quantity sku]
  relaxed = solve.call(src,owners.merge(saved:false))
  raise unless relaxed[:term][:dependencies].empty?
  raise unless relaxed[:post_init] == "::Hash[::Integer?, { count: ::Integer?, code: ::String? }]"
  raise unless FoldStorage.lookup(relaxed,reader)[:result] == "{ count: ::Integer?, code: ::String? }?"
  raise unless FoldStorage.project(relaxed,code)[:result] == "::String?"
  raise if solve.call(src,owners.except(:saved))
  puts JSON.generate(result.merge(relaxed:,exit_fact:,forward:,contract:,signatures:,projected:,facts:Digest::SHA256.file(facts).hexdigest))
end
