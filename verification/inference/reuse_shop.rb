# frozen_string_literal: true
require "test_helper"
require_relative "reuse_binding"

Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  paths = %w[order line_item].map { |n| "app/models/#{n}.rb" }
  additions = [<<~CODE, <<~CODE]
    def latest_line = LineItem.log_for(self)
    def maybe_line = LineItem.optional_for(self)
    def external_line(owner) = LineItem.log_for(owner)
  CODE
    def self.ensure_record(attrs)
      recent = attrs[:order].line_items.last
      return recent if recent && attrs[:sku] == recent.sku
      LineItem.create!(attrs)
    end
    def self.log_for(order)
      ensure_record(order: order, sku: "AB")
    end
    def self.optional_for(order)
      return if order.note.nil?
      ensure_record(order: order, sku: "CD")
    end
  CODE
  sources = paths.zip(additions).to_h do |path,addition|
    file = File.join(root,path)
    source = File.read(file).sub(/end\s*\z/) { addition+"end\n" }
    File.write(file,source)
    [path,source]
  end
  status,out,err = Shop.sigfactory(root,"rbs")
  raise [out,err].inspect unless status.zero?
  data = File.read(File.join(root,Sigfactory::Workspace::FACTS))
  boot = Digest::SHA256.hexdigest(data)
  links = {}
  JSON.parse(data).fetch("models").each do |model|
    model["associations"].each do |a|
      next unless a["collection"] && a["macro"] == "has_many" && !a["held"] && !a["polymorphic"] && !a["scoped"]
      links[[model["name"],a["name"].to_sym]] = {kind: :has_many,target:a["model"],complete:true,dependencies:[boot,a]}
    end
  end
  rows = NormalTailGraph.index(sources)
  summary = rows.values.filter_map { RecordReuse.summary(_1) }.fetch(0)
  results = {}
  rows.each_value do |caller|
    next unless %i[latest_line maybe_line external_line].include?(caller[:key].last)
    call = caller[:fn].body.body.last
    target = rows.fetch([call.receiver.name.to_s,:singleton,call.name])
    dispatch = {NormalTailGraph.site(caller,call)=>{wrapper:target[:digest],complete:true,
      dependencies:[boot,"fixed receiver and helper dispatch, normal AR creation and cache integrity"]}}
    raise if ReuseBinding.derive(caller,target,call,summary,{},dispatch)
    proof = ReuseBinding.derive(caller,target,call,summary,links,dispatch) or next
    results[caller[:key].last] = proof[:types]
  end
  raise results.inspect unless results.keys.sort == [:latest_line,:maybe_line]
  file = File.join(root,"sig/sigfactory/order.rbs")
  text = File.read(file)
  2.times do |i|
    if i == 1
      results.each do |name,types|
        text.sub!(/(def #{name}: .* -> )untyped$/, "\\1(#{types.join(" | ")})")
      end
      File.write(file,text)
    end
    project = Shop.project(root)
    diagnostics = project.diagnostics.map { |d,_| [d.line,d.message] }
    puts JSON.generate(boot:,results:,signatures:text.lines.grep(/def (latest_line|maybe_line|external_line):/),
      diagnostics:,failed:project.failed.keys)
  end
end
