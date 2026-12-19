# frozen_string_literal: true
require_relative "inventory"
require "fileutils"

# Only project into generated declaration sites. Do not change the
# population of app method slots. Field analysis must be freshly replayed.
root, upstream, fields, dest = ARGV
raise if File.exist?(dest)
plans = JSON.parse(File.read("#{upstream}/plan.json"))
active = JSON.parse(File.readlines("#{upstream}/results.json").last).to_h
rows = Inventory.measure(root,"#{fields}/sig")
before = JSON.parse(File.read("#{upstream}/after.json"))
raise "different inputs" unless rows.map { _1.values_at(:key,:sha,:types) }.to_json ==
  before.map { _1.values_at("key","sha","types") }.to_json
edits = []
texts = {}
rows.each do |r|
  owner,kind,name = r[:key]
  next unless kind == :instance
  sources = plans.select { _1["owner"] == r[:key].map(&:to_s) && active[_1["id"]] }
  next if sources.empty?
  source = File.read("#{root}/#{r[:path]}")
  text = texts[r[:file]] ||= File.read("#{fields}/sig/#{r[:file]}")
  put = lambda do |line,type,parent,conditions|
    from = "  #{line}untyped\n"
    next unless text.lines.count(from) == 1
    text.sub!(from,"  #{line}#{type}\n")
    edits << {owner:owner,site:line,type:type,parent:parent.fetch("id"),source:r[:sha],
      requires:conditions,verified:false}
  end
  reader = " () ?{ (?) -> untyped } -> "
  if name == :initialize && r[:body] == "super" &&
      (m = /^class #{Regexp.escape(owner.delete_prefix("::"))} < Data.define\(:(\w+), :(\w+)\)$/.match(source))
    m.captures.each_with_index do |field,i|
      p = sources.find { _1["slot"] == i }
      next unless p && r[:params][i].start_with?("#{field}:")
      put.call("def #{field}:"+reader,active[p["id"]],p,["Data reader stores keyword","all construction obeys input profile"])
    end
  end
  sources.each do |p|
    if p["rule"] == "integerProduct" && p["deps"].include?("frozen integer range")
      put.call("RATES: ","::Hash[::String, ::Integer]",p,["literal keys and values","no constant rebinding"])
    elsif p["rule"] == "column" && (key = p["deps"].grep(%r{^CurrentAttributes/}).first)
      field = key.split("/").last
      model = p["deps"].grep(%r{^unique schema reader/}).fetch(0).split("/")[1]
      conditions = ["CurrentAttributes class and instance access same state","every write nil or #{model}"]
      ["","self."].each { put.call("def #{_1}#{field}:"+reader,"::#{model}?",p,conditions) }
      put.call("def self.#{name}:"+reader,active[p["id"]],p,conditions)
    end
  end
end
Dir.mkdir(dest)
FileUtils.cp_r("#{fields}/sig","#{dest}/sig")
texts.each do |file,s|
  RBS::Parser.parse_signature(s)
  File.write("#{dest}/sig/#{file}",s)
end
File.write("#{dest}/project.json",JSON.pretty_generate({changes:edits,
  upstream:Digest::SHA256.file("#{upstream}/plan.json").hexdigest,
  fields:Digest::SHA256.file("#{fields}/fields.json").hexdigest,
  revoke:"regenerate fields then projections on any input change"}))
puts edits.size
