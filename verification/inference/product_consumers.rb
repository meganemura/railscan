# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")

app,out,*audits = ARGV
Dir.mkdir(out)
proof = []
reports = audits.map { JSON.parse(File.read(_1)) }
raise unless reports.size == 2
fixture = ENV.fetch("PROBE","key_export")
variants = case fixture
           when "key_export" then %w[mono poly]
           when "history_probes" then %w[generated primary]
           else raise
           end
history = fixture == "history_probes"
reports.each { _1.shift if history }
raise unless reports.all? { _1.size == variants.size }
variants.each_with_index do |variant,i|
  source = File.join(File.dirname(out),variant)
  dst = "#{out}/#{i}"
  FileUtils.cp_r(source,dst)
  rows = Inventory.measure(app,"#{source}/sig")
  edits = []
  rows.select { _1[:path] == "app/services/#{fixture}.rb" }.each do |r|
    node = r[:node].body.body.fetch(0)
    raise unless node.slice == r[:body] && Prism::CallNode === node && node.slice.ascii_only?
    key = [r[:path],{"line"=>node.location.start_line,"column"=>node.location.start_column},
           {"line"=>node.location.end_line,"column"=>node.location.end_column},node.name.to_s]
    evidence = reports.map do |pair|
      check = pair.fetch(i)
      raise unless check["entries"].empty?
      hits = check["calls"].zip(check["expressions"]).select { |c,_| c.first == key }
      raise unless hits.one? && hits.first.first[1] == "typed"
      hits.first
    end
    next if evidence.all? { _1.last.first == "open" }
    raise unless evidence.all? { _1.last.first == "specified" }
    types = evidence.map { _1.last[1] }.uniq
    raise unless types.one? && Inventory.concrete?(types.first)
    edits << [r[:decl],r[:decl].delete_suffix(r[:types].last)+types.first]
    proof << {variant:i,source:r.slice(:path,:site,:sha,:key,:decl),evidence:,result:types.first}
  end
  raise unless edits.size == (history ? [60,64].fetch(i) : 4)
  file = "#{dst}/sig/#{fixture}.rbs"
  t = File.read(file)
  edits.each { |old,new_decl| raise unless t.sub!(old,new_decl) }
  File.write(file,t)
  p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{dst}/sig"))]
end
File.write("#{out}/positions.json",JSON.pretty_generate({verified:false,proof:}))
