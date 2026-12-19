# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
ENV["COUNT_BRANCHES"] = "1"
require "test_helper"
require_relative "spine_exits"
require_relative "spine_cache"
source = <<~APP
  class Listing
    def selected
      @customer ? Customer : LineItem
    end
    def absent(reason)
      @rows = selected.none
    end
    def fetch
      query = Order.listed(@customer)
      return absent("no selection") if @skip
      query.merge!(Customer.where(id: 1))
      query.limit(20).offset(0).for_display(@customer).to_a
    end
    def rows
      @rows ||= fetch
    end
  end
APP
if ENV["CONSUMER"]
  source = source.sub(/end\s*\z/, <<~APP)
    def flags
      rows.map { |row| flag(row) }
    end
    def flag(record)
      record.present?
    end
    private :flag
    end
  APP
end
if ENV["EMPTY_MAP"]
  source = source.sub(/end\s*\z/, "  def wrapped = rows.map(&:gift_wrap?)\nend\n")
end
if ENV["ALIAS_MAP"]
  source = source.sub("def wrapped = rows.map(&:gift_wrap?)") { "def wrapped\n    original = rows\n    copy = original\n    original = nil\n    copy.map(&:gift_wrap?)\n  end" }
end
if ENV["FORWARD_MAP"]
  source = source.sub("def wrapped = rows.map(&:gift_wrap?)") do
    <<~APP
      def wrapped
        ref = rows
        picked = ref
        ref = nil
        collect_flags(picked)
      end
      def collect_flags(records)
        records.map(&:gift_wrap?)
      end
      private :collect_flags
    APP
  end
end
Dir.mktmpdir do |root|

  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/listing.rb"
  File.write(File.join(root,path),source)
  order = File.join(root,"app/models/order.rb")
  File.write(order,File.read(order).sub("  include Printable", <<~APP))
    scope :listed, ->(user) { joins(:customer).merge(Customer.where(id: 1)).preload(:customer) }
    scope :for_display, ->(user) { preload(:line_items) }
    include Printable
  APP
  proof = SpineExits.join(source,RelationSpine.trace(source,:fetch,CountScopeGraph.index(root))) or raise
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  dir = File.join(root,"sig/sigfactory")
  file = File.join(dir,"listing.rbs")
  raw = File.read(file)
  proof[:boot] = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  proof[:selector].last.each do |model|
    path_rbs = File.join(dir,model.gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rbs")
    raise unless File.read(path_rbs).include?("def self.none: () -> ::#{model}::ActiveRecord_Relation")
  end
  snapshot = lambda do
    pjt = Shop.project(root)
    pjt.returning_nil(true)
    {calls:pjt.calls([path]).map(&:to_h),diagnostics:pjt.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:pjt.failed.keys}
  end
  before = snapshot.call
  puts JSON.generate(raw:,proof:,before:)
  candidate = raw.dup
  cache = SpineCache.derive(source,proof,:rows) or raise
  puts JSON.generate(cache:)
  union = "(#{cache[:values].join(" | ")})"
  {fetch:union,rows:union,absent:"(#{proof[:helper].last.join(' | ')})"}.each do |name,value|
    candidate.sub!(/(def #{name}: .* -> )untyped$/) { $1+value }
  end
  candidate.sub!("class ::Listing\n","class ::Listing\n  @rows: #{union}?\n") unless candidate.include?("@rows:")
  # Empty alternatives constrain the yield only under a closed producer proof.
  if ENV["EMPTY_MAP"]
    require_relative "empty_map"
    sigs = {"Order"=>File.read(File.join(dir,"order.rbs"))}
    mapped = EmptyMap.project(source,cache,sigs,closed:true) or raise
    raise if EmptyMap.project(source,cache,sigs,closed:false)
    raise if EmptyMap.project(source,cache,{"Order"=>""},closed:true)
    candidate.sub!(/(def wrapped: .* -> )untyped$/) { $1+mapped[:result] }
    puts JSON.generate(mapped:)
  end
  if ENV["BOTTOM_MAP"]
    require_relative "empty_enumeration"
    entry = {boot:proof[:boot],targets:proof[:helper].last,sealed:true,standard:true,unmodified:true,only_map:true}
    narrowed = EmptyEnumeration.refine(cache,source,candidate,entry) or raise
    [:sealed,:standard,:unmodified,:only_map].each do |key|
      raise if EmptyEnumeration.refine(cache,source,candidate,entry.merge(key=>false))
    end
    candidate = narrowed[:text]
    puts JSON.generate(narrowed:)
  end
  if ENV["FORWARD_MAP"]
    edge = mapped.fetch(:forward)
    File.write(file,candidate)
    partial = snapshot.call
    calls = partial[:calls].select { _1[:name].to_s == edge[:callee].to_s }
    raise unless calls.one? && calls.first[:reached] == ["::Listing##{edge[:callee]}"] && calls.first[:line] == edge[:line]
    actual = calls.first[:arguments].first.last
    puts JSON.generate(edge:,actual:,partial:)
    raise unless actual.scan("::Enumerable[bot]").size == 2 && actual.include?("::Array[::Order]")
    candidate.sub!("private def #{edge[:callee]}: (untyped #{edge[:parameter]})","private def #{edge[:callee]}: (#{actual} #{edge[:parameter]})") or raise
    candidate.sub!(/(private def #{edge[:callee]}: .* -> )untyped$/) { $1+mapped[:result] } or raise
  end
  if ENV["OUTPUT_ONLY"]

    candidate = candidate.sub(/(def rows: .* -> ).*$/) { $1+"untyped" }
    raise unless raw.lines.grep(/def rows:/) == candidate.lines.grep(/def rows:/)
  end
  RBS::Parser.parse_signature(candidate)
  File.write(file,candidate)
  after = snapshot.call
  puts JSON.generate(candidate:,after:)
  if ENV["CONSUMER"]
    require_relative "spine_consumer"
    if ENV["BOTTOM_MAP"]
      calls = after[:calls].select { _1[:name].to_s == "flag" }
      puts JSON.generate(block_inputs:calls.map { _1[:arguments] })
    end
    consumer = SpineConsumer.project(cache,after,source,dir,candidate,empty:!!ENV["BOTTOM_MAP"]) or raise
    File.write(file,consumer[:text])
    final = snapshot.call
    hits = final[:calls].select { |c| c[:name].to_s == "present?" }
    raise unless hits.one? && hits.first[:reached] == ["::ActiveRecord::Core#present?"] && final[:diagnostics] == before[:diagnostics]
    puts JSON.generate(consumer:,final:)
  end
  File.write(file,raw)
  raise unless before == snapshot.call
  runner = <<~APP
    raise unless Listing.new.rows.instance_of?(Array)
    [true,false].each do |flag|
      x = Listing.new
      x.instance_variable_set(:@customer,flag)
      x.instance_variable_set(:@skip,true)
      raise unless x.rows.klass == (flag ? Customer : LineItem) && x.rows.equal?(x.rows)
    end
  APP
  if ENV["CONSUMER"]
    runner += <<~APP
      [Order,Customer,LineItem].each do |klass|
        record = klass.new
        raise unless record.method(:present?).owner == ActiveRecord::Core
        x = Listing.new
        x.instance_variable_set(:@rows,[record]) if klass == Order
        raise unless x.send(:flag,record) == true
        raise unless x.flags == [true] if klass == Order
      end
    APP
  end
  if ENV["EMPTY_MAP"]
    runner += <<~APP
      x = Listing.new
      x.instance_variable_set(:@skip,true)
      raise unless x.wrapped == []
      y = Listing.new
      y.instance_variable_set(:@rows, [Order.new])
      raise unless y.wrapped == [false]
    APP
  end
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
end
