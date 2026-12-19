# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "record_cells"
source = <<~APP
  class Payload
    def initialize
      @page = 1
      @order = :score
    end
    def record(query)
      {q: query, page: @page, order: @order}
    end
    def page_value(query)
      record(query)[:page]
    end
    def order_value(query)
      record(query)[:order]
    end
    def text
      record("ruby")[:q]
    end
    def number
      record(12)[:q]
    end
    def self.cold = allocate
  end
APP
if ENV["STORED"]
  source = source.sub("def initialize","def initialize(input)\n    @query = input")
    .sub("def record(query)","def record").sub("q: query","q: @query")
    .gsub(/record\([^)]*\)\[/,"record[")
end
if ENV["FRESH"]
  source = source.sub(/end\s*\z/, <<~APP)
    def self.lookup = Payload.new("rails").record[:q]
    def self.serial = Payload.new(42).record[:q]
    end
  APP
end
Dir.mktmpdir do |root|


  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/payload.rb"
  File.write(File.join(root,path),source)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  file = File.join(root,"sig/sigfactory/payload.rbs")
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  raw = File.read(file)
  snapshot = lambda do |text|
    File.write(file,text)
    pjt = Shop.project(root)
    pjt.returning_nil(true)
    {bodies:pjt.results([path]).map { _1.to_h.slice(:name,:body) },calls:pjt.calls([path]).map(&:to_h),
     diagnostics:pjt.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:pjt.failed.keys}
  end
  before = snapshot.call(raw)
  puts JSON.generate(raw:,before:)
  row = RecordCells.shape(source,:record)
  if ENV["STORED"]
    require_relative "stored_record"
    raise if RecordCells.bind(source,row,raw,boot)
    partial = StoredRecord.project(source,row,raw,boot,before) or raise
    puts JSON.generate(partial:,after:snapshot.call(partial[:text]))
    if ENV["FRESH"]
      require_relative "fresh_record"
      entry = {boot:,standard:true,stable:true,exact:true}
      fresh = FreshRecord.project(source,partial,entry) or raise
      raise if FreshRecord.project(source,partial,entry.merge(exact:false))
      puts JSON.generate(fresh:,closed:snapshot.call(fresh[:text]))
      if ENV["UNION"]
        require_relative "union_record"
        union = UnionRecord.derive(source,raw,fresh,closed:true) or raise
        raise if UnionRecord.derive(source,raw,fresh,closed:false)
        if ENV["FAMILY"]
          require_relative "construction_family"
          family = {boot:,closed:true,no_escape:true}
          union = ConstructionFamily.project(source,raw,fresh,before,family) or raise
          raise if ConstructionFamily.project(source,raw,fresh,before,family.merge(closed:false))
          raise if ConstructionFamily.project(source,raw,fresh,before,family.merge(no_escape:false))
          raise if ConstructionFamily.project(source,raw,fresh,before.merge(calls:[]),family)
        end
        typed = snapshot.call(union[:text])

        puts JSON.generate(union:,typed:)
        if ENV["UNION_FIELD"]
          text = union[:text].dup
          typed[:bodies].each do |result|
            next unless result[:body] == "Item"
            text.sub!(/(def #{result[:name]}: .* -> )untyped$/) { $1+"Item" }
          end
          fresh[:evidence].each do |e|
            raise unless typed[:bodies].one? { _1[:name].to_s == e[:method].to_s && _1[:body] == e[:type] }
            text.sub!(/(def self\.#{e[:method]}: .* -> )untyped$/) { $1+e[:type] }
          end
          puts JSON.generate(text:,final:snapshot.call(text))
        end
      end

    end
    raise unless snapshot.call(raw) == before

    next
  end
  proof = RecordCells.bind(source,row,raw,boot) or raise

  raise if RecordCells.bind(source,row,raw.sub("@page: ::Integer | nil","@page: ::Integer"),boot)
  candidate = raw.sub(/def record: .*$/) { "def record: "+proof[:type] }
  after = snapshot.call(candidate)
  puts JSON.generate(candidate:,proof:,after:)
  final = RecordCells.readers(proof,source,candidate,after) or raise
  puts JSON.generate(final:,closed:snapshot.call(final[:text]))
  raise unless snapshot.call(raw) == before
end
