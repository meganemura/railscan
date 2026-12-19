# frozen_string_literal: true

require_relative "job_inventory"
require "fileutils"
require "tmpdir"

# The outer Hash[K,V] from a checker can lose both key/value correlation
# and unknown values. Only exact, all-producer evidence is useful here.
class Payloads
  def initialize(root,project)
    @root = root
    @models = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))["models"].map { "::#{_1.fetch('name')}" }
    @calls = project.call_files(project.checked_files).to_h { [_1["path"],_1["calls"]] }
    raise unless project.failed.empty?
  end

  def shape(c)
    return unless c["kind"] == "typed" && c["reached"] == ["::ActiveJob::Enqueuing::ClassMethods#perform_later"] &&
      c["name"] == "perform_later" && !c["spread"] && c["keywords"].empty? &&
      c["arguments"].one? && c["arguments"].first.first == "hash"
    path = c.fetch("path")
    ast = Prism.parse_file("#{@root}/#{path}")
    raise path unless ast.success?
    nodes = [ast.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    matching = nodes.grep(Prism::CallNode).select { _1.name == :perform_later && _1.location.start_line == c["line"] }
    return unless matching.one? && !matching.first.block
    args = matching.first.arguments&.arguments
    return unless args&.one? && Prism::HashNode === args.first
    fields = record_fields(args.first,path)
    return unless fields
    {path:,sha:Digest::SHA256.file("#{@root}/#{path}").hexdigest,fields:,call:c}
  end

  def record_fields(node,path)
    fields = {}
    node.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      name = pair.key.unescaped
      return if fields.key?(name) || name.start_with?("_aj_") || !name.match?(/\A[a-z_]\w*\z/)
      value = pair.value
      loc = value.location
      children = nil
      type = case value
             when Prism::HashNode
               children = record_fields(value,path)
               return unless children
               self.class.join([{fields:children}])
             when Prism::IntegerNode then "::Integer"
             when Prism::StringNode then "::String"
             when Prism::TrueNode,Prism::FalseNode then "bool"
             when Prism::CallNode
               matches = @calls.fetch(path).select do |r|
                 r["method_name"] == value.name.to_s && r["kind"] == "typed" &&
                   r["start"].values_at("line","column") == [loc.start_line,loc.start_character_column] &&
                   r["end"].values_at("line","column") == [loc.end_line,loc.end_character_column]
               end
               DeliveryDomains.input(matches.first["return_type"],@models) if matches.one?
             end
      fields[name] = {type:,children:,start:loc.start_offset,end:loc.end_offset}
    end
    fields
  end

  # A normal Enumerable#map with a single call as block body. The element
  # type comes from the checked call, not from the enclosing array.
  def self.map_exit(node,path,positions)
    return unless Prism::StatementsNode === node.body && node.body.body.one?
    call = node.body.body.first
    return unless Prism::CallNode === call && call.name == :map && !call.safe_navigation? && !call.arguments
    block = call.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
    formal = block.parameters&.parameters&.requireds
    return unless formal&.one? && Prism::RequiredParameterNode === formal.first
    leaf = block.body.body.first
    current = leaf
    chain = []
    while Prism::CallNode === current
      return if current.block || current.arguments || current.safe_navigation?
      chain << current
      current = current.receiver
    end
    return unless chain.any? && Prism::LocalVariableReadNode === current && current.name == formal.first.name
    select = lambda do |expr|
      loc = expr.location
      hits = positions.select do |(file,a,b,name),kind,*|
        file == path && kind == "typed" && expr.name.to_s == name &&
          a.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
          b.values_at("line","column") == [loc.end_line,loc.end_character_column]
      end
      hits.first if hits.one?
    end
    links = chain.map { select.call(_1) }
    return if links.any?(&:nil?)
    heads = positions.select do |(file,a,_,name),kind,*|
      file == path && name == "map" && kind == "typed" &&
        a.values_at("line","column") == [call.location.start_line,call.location.start_character_column]
    end
    return unless heads.one? && heads.first.last == ["::Enumerable#map"]
    model = heads.first[2].to_s[/\A::([\w:]+)::ActiveRecord_(?:Associations_CollectionProxy|Relation)\z/,1]
    return unless model && links.last[2] == "::#{model}"
    element = links.first[3].to_s
    return unless element.match?(/\A::[A-Z][\w:]*\z/)
    {type:"::Array[#{element}]",model:,formal:formal.first.location.start_offset,links:,head:heads.first,
      requires:"standard Enumerable map with one yielded model per element, no nonlocal exits or intervening changes"}
  end

  # Keep mutually exclusive keys in separate alternatives. Never infer
  # presence for an absent key or drop an unknown producer.
  def self.variants(inputs)
    return if inputs.empty? || inputs.any?(&:nil?)
    fields = inputs.map { _1.fetch(:fields) }
    common = fields.map(&:keys).reduce(:&)
    return unless common.any? { |key| fields.all? { _1.fetch(key)[:type] } }
    groups = inputs.group_by { _1.fetch(:fields).keys.sort }
    alternatives = groups.values.map { join(_1) }
    return if alternatives.any?(&:nil?)
    type = alternatives.one? ? alternatives.first : "(#{alternatives.sort.join(' | ')})"
    RBS::Parser.parse_type(type)
    type
  end

  def self.join(inputs)
    return if inputs.empty? || inputs.any?(&:nil?)
    keys = inputs.map { _1[:fields].keys.sort }.uniq
    return unless keys.one? && keys.first.any?
    fields = keys.first.to_h do |key|
      types = inputs.map { _1[:fields].fetch(key)[:type] }.uniq
      [key,types.include?(nil) ? "top" : types.sort.join(" | ")]
    end
    return if fields.values.all? { _1 == "top" }
    type = "{ "+fields.map { |k,v| "#{k}: #{v}" }.join(", ")+" }"
    RBS::Parser.parse_type(type)
    type
  end
end

if $PROGRAM_NAME == __FILE__
  app,report,out = ARGV
  Dir.mkdir(out)
  prepared, = Sigfactory::CLI.new(root:app).send(:prepare,frozen:true)
  data = JSON.parse(File.read(report))
  raise unless prepared.class.name == data["checker"] && data["failed"].empty? && data["missing"].empty?
  src = "#{app}/sig/sigfactory"
  defs = Inventory.measure(app,src)
  generator = Payloads.new(app,prepared)
  rows = data["rows"].filter_map do |r|
    next unless r["override"] && r["before"] == ["untyped","untyped"] && r["unresolved"].empty?
    origins = r["producers"].map { generator.shape(_1) }
    type = ENV["VARIANTS"] == "1" ? Payloads.variants(origins) : Payloads.join(origins)
    next unless type
    found = defs.select { _1[:sha] == r["sha"] && _1[:path] == r["path"] && _1[:node].name_loc.start_offset == r["def_byte"] }
    raise unless found.one? && found.first[:types] == r["before"]
    f = found.first[:member].overloads.first.method_type.type
    next unless f.required_positionals.one?
    {file:found.first[:file],owner:r["owner"],path:r["path"],sha:r["sha"],type:,origins:,
      parameter:f.required_positionals.first.type.location,output:f.return_type.location}
  end
  reviews = []
  %w[baseline inputs outputs].each do |phase|
    sig = "#{out}/#{phase}"
    FileUtils.cp_r(src,sig)
    edits = Hash.new { |h,k| h[k] = [] }
    rows.each do |row|
      next if phase == "baseline"
      edits[row[:file]] << [row[:parameter],row[:type]]
      edits[row[:file]] << [row[:output],row[:result]] if row[:result] && phase == "outputs"
    end
    edits.each do |file,list|
      text = File.read("#{src}/#{file}")
      list.sort_by { _1.first.start_pos }.reverse_each do |loc,t|
        raise unless text[loc.start_pos...loc.end_pos] == "untyped"
        text[loc.start_pos...loc.end_pos] = t
      end
      RBS::Parser.parse_signature(text)
      File.write("#{sig}/#{file}",text)
    end
    Dir.mktmpdir do |copy|
      %w[Steepfile app test].each { FileUtils.cp_r("#{app}/#{_1}",copy) }
      prepared.checked_files.each { File.write("#{copy}/#{_1}",prepared.source(_1)) }
      Dir.mkdir("#{copy}/sig")
      FileUtils.cp_r(sig,"#{copy}/sig/sigfactory")
      project = Sigfactory::Project.open(copy)
      project.reading(Sigfactory::Facts.load("#{app}/.sigfactory/facts.json").libraries.loaded)
      notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
      positions = project.call_files(project.checked_files).flat_map do |f|
        raise unless f["status"] == "typed"
        f["calls"].map { [[f["path"],*_1.values_at("start","end","method_name")],_1["kind"],_1["receiver_type"],_1["return_type"],_1["method_decls"]] }
      end
      raise unless project.failed.empty?
      if phase == "inputs"
        results = project.results(project.checked_files)
        rows.each do |r|
          bodies = results.select { _1.owner == r[:owner] && !_1.singleton && _1.name == "perform" && _1.path == r[:path] }
          next unless bodies.one? && bodies.first.returns.empty?
          value = bodies.first.body.to_s
          r[:body] = bodies.first.to_h
          if value == "::Array[untyped]"
            original = defs.find { _1[:path] == r[:path] && _1[:key] == [r[:owner],:instance,:perform] }
            r[:map] = Payloads.map_exit(original.fetch(:node),r[:path],positions)
            value = r[:map][:type] if r[:map]
          end
          r[:result] = value if value.match?(/\A::Array\[::[\w:]+\]\z/)
        end
      end
      summary = Inventory.summary(Inventory.measure(app,sig))
      p [phase,summary,positions.length,positions.count { _1[1]=="typed" },notes.size]
      reviews << {phase:,summary:,positions:,notes:}
    end
  end
  File.write("#{out}/report.json",JSON.pretty_generate({verified:false,reviews:,rows:rows.map { _1.except(:parameter,:output) },
    requires:["all deliveries including historical, external and direct calls conform to the guaranteed fields",
              "standard ActiveJob round trip retaining symbol keys and GlobalID class, stable loaded models and associations"]}))
  reviews.each do |r|
    raise unless r[:notes] == reviews.first[:notes] && r[:positions].map(&:first).tally == reviews.first[:positions].map(&:first).tally
    typed = ->(x) { x[:positions].select { _1[1]=="typed" }.map(&:first).tally }
    current = typed.call(r)
    raise unless typed.call(reviews.first).all? { |k,n| current.fetch(k,0) >= n }
  end
end
