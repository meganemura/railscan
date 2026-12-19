# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require "contracts/gems/actionpack/strong_parameters/strong_parameters"
require_relative "filtered_fields"
require_relative "permit_dependencies"
source = <<~APP
  class Criteria
    def initialize(input)
      @query = input[:q]
    end
    def payload
      {q: @query}
    end
    def value
      payload[:q]
    end
  end
APP
controller = <<~APP
  class FiltersController < ActionController::Base
    def build
      Criteria.new(filtered)
    end
    def filtered
      params.permit(:q, :page)
    end
    def blank
      Criteria.new({page: 1})
    end
  end
APP
if ENV["CHOICES"]
  source = source.sub("      @query = input[:q]".strip, <<~'APP'.strip).sub("{q: @query}", "{q: @query, order: @order, kind: @kind}")
    @query = input[:q]
    @order = if %w[new old].include? input[:order]
      input[:order].to_sym
    else
      :new
    end
    @kind = if %w[news posts].include? input[:kind]
      input[:kind].to_sym
    else
      :posts
    end
  APP
  source = source.sub("  def value", "  def ordering = payload[:order]\n  def category = payload[:kind]\n  def value")
  controller = controller.sub(":q, :page",":q, :page, :order, :kind")
end
if ENV["NUMERIC"]
  raise unless ENV["CHOICES"]
  source = source.sub("  end\n  def payload","    @page = input[:page].to_i\n    @page = 1 if @page == 0\n  end\n  def page = payload[:page]\n  def payload")
    .sub("kind: @kind}", "kind: @kind, page: @page}")
end
if ENV["SITES"]
  controller = controller.sub("  def build", <<~'CODE'.chomp)
    def direct = Criteria.new(filtered).payload[:q]
    def absent = Criteria.new({page: 1}).payload[:q]
    def external(raw) = Criteria.new(raw).payload[:q]
    def build
  CODE
end
if ENV["COPIES"]
  raise unless ENV["SITES"]
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def copied
      criteria = Criteria.new(filtered)
      snapshot = criteria
      snapshot.payload[:q]
    end
    def overwritten(raw)
      criteria = Criteria.new(filtered)
      criteria = Criteria.new(raw)
      criteria.payload[:q]
    end
    def build
  CODE
end
if ENV["BRANCH"]
  raise unless ENV["SITES"]
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def chosen(flag)
      criteria = if flag
        Criteria.new(filtered)
      else
        Criteria.new({page: 1})
      end
      criteria.payload[:q]
    end
    def mixed(raw)
      criteria = if raw
        Criteria.new(raw)
      else
        Criteria.new(filtered)
      end
      criteria.payload[:q]
    end
    def build
  CODE
end
if ENV["GUARDS"]
  raise unless ENV["SITES"]
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def guarded(flag)
      return nil unless flag
      Criteria.new(filtered).payload[:q]
    end
    def exceptional(flag)
      raise "invalid" if flag
      Criteria.new(filtered).payload[:q]
    end
    def arbitrary(raw)
      return raw if raw
      Criteria.new(filtered).payload[:q]
    end
    def build
  CODE
end
if ENV["READERS"]
  raise unless ENV["SITES"]
  source = source.sub("  def value", "  def forward = value\n  def value")
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def wrapped = Criteria.new(filtered).value
    def forwarded = Criteria.new(filtered).forward
    def unknown(raw) = Criteria.new(raw).forward
    def build
  CODE
end
if ENV["CYCLE"]
  raise unless ENV["SITES"]
  source = source.sub("  def value", <<~'CODE'.chomp)
    def first
      if @query
        value
      else
        second
      end
    end
    def second
      if @query
        first
      else
        payload[:q]
      end
    end
    def value
  CODE
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def left = Criteria.new(filtered).first
    def right = Criteria.new({page: 1}).second
    def open_cycle(raw) = Criteria.new(raw).first
    def build
  CODE
end
if ENV["ALIASES"]
  raise unless ENV["SITES"]
  source = source.sub(/end\n\z/, "  alias saved value\n  alias again saved\nend\n")
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def saved_input = Criteria.new(filtered).saved
    def saved_empty = Criteria.new({page: 1}).again
    def saved_raw(raw) = Criteria.new(raw).again
    def build
  CODE
end
if ENV["MAPPED"]
  raise unless ENV["SITES"]
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def many
      [filtered, {page: 1}].map { |input| Criteria.new(input).value }
    end
    def missing
      [{page: 1}, {page: 2}].map { |input| Criteria.new(input).payload[:q] }
    end
    def mixed_many(raw)
      [filtered, raw].map { |input| Criteria.new(input).value }
    end
    def build
  CODE
end
if ENV["YIELDED"]
  raise unless ENV["SITES"]
  controller = controller.sub("def build", <<~'CODE'.chomp)
    def transform
      [filtered, {page: 1}].map { |item| yield item }
    end
    def transformed
      transform { |input| Criteria.new(input).value }
    end
    def other(raw)
      transform { |input| Criteria.new(raw).value }
    end
    def build
  CODE
end
if ENV["PRIVATE_INPUT"]
  raise unless ENV["SITES"]
  controller = controller.sub(/end\n\z/, <<~'CODE')
    def selected = extract(filtered)
    def empty = extract({page: 1})
    private
    def extract(data)
      Criteria.new(data).value
    end
    end
  CODE
end
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  config = File.join(root,"config/application.rb")
  File.write(config,File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
  path = "app/models/criteria.rb"
  client = "app/controllers/filters_controller.rb"
  FileUtils.mkdir_p(File.join(root,"app/controllers"))
  File.write(File.join(root,path),source)
  File.write(File.join(root,client),controller)
  runner = <<~APP
    p = ActionController::Parameters
    sample = [nil,false,1,"x",[],{a:1}].map { |v| Criteria.new(p.new(q:v).permit(:q,:page)).value }
    raise unless sample == [nil,false,1,"x",nil,nil] && Criteria.new({page:1}).value.nil?
    if Criteria.method_defined?(:first) && Criteria.method_defined?(:second)
      rows = [nil,false,1,"x"].map { |v| Criteria.new(p.new(q:v).permit(:q)) }
      raise unless rows.map(&:first) == [nil,false,1,"x"] && rows.map(&:second) == [nil,false,1,"x"]
    end
    data = {pid:Process.pid,raw:Digest::SHA256.file(raw).hexdigest,table:p::PERMITTED_SCALAR_TYPES.map(&:name),owners:[:permit,:[]].map { |n| p.instance_method(n).owner.name },
      params:FiltersController.instance_method(:params).owner.name,source:p.instance_method(:permit).source_location.first}
    require #{File.expand_path("copied_definition.rb",__dir__).inspect}
    data[:permit_chain] = [:permit,:permit_filters,:permit!].map do |name|
      method = p.instance_method(name)
      [name,method.owner.name,method.original_name,*method.source_location]
    end
    data[:aliases] = CopiedDefinition.capture(Criteria,"app/models/criteria.rb")
    File.write("permit.json",JSON.generate(data))
  APP
  workspace = Sigfactory::Workspace
  original = workspace::RUNNER
  shim = File.join(root,".sigfactory","observe.rb")
  FileUtils.mkdir_p(File.dirname(shim))
  File.write(shim, <<~APP)
    load #{original.dump}
    raw = ARGV.fetch(0)
    ENV["BRIDGE_FACTS"] = raw
    ENV["BRIDGE_LOCATIONS"] = "permit.locations"
    ENV["BRIDGE_PERMIT"] = "Criteria,FiltersController,filtered,query,value,payload,first,second,forward,saved,again"
    load #{File.expand_path("permit_boot.rb",__dir__).dump}
    if FiltersController.private_method_defined?(:extract)
      observed = JSON.parse(File.read("permit.locations.permit"))
      observed.fetch("targets")["FiltersController#extract"] = PermitBoot.witness(FiltersController,:extract,Dir.pwd)
      File.write("permit.locations.permit",JSON.generate(observed))
    end
    if FiltersController.method_defined?(:transform)
      observed = JSON.parse(File.read("permit.locations.permit"))
      observed.fetch("targets")["FiltersController#transform"] = PermitBoot.witness(FiltersController,:transform,Dir.pwd)
      File.write("permit.locations.permit",JSON.generate(observed))
    end
    File.binwrite("permit.raw",File.binread(raw))
    #{runner}
  APP
  begin
    workspace.send(:remove_const,:RUNNER)
    workspace.const_set(:RUNNER,shim)
    status,out,err = Shop.sigfactory(root,"rbs")
  ensure
    workspace.send(:remove_const,:RUNNER)
    workspace.const_set(:RUNNER,original)
  end
  raise out+err unless status.zero?
  dir = File.join(root,"sig/sigfactory")
  file = File.join(dir,"criteria.rbs")
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  raw = File.read(file)
  snapshot = lambda do
    pjt = Shop.project(root)
    pjt.returning_nil(true)
    paths = [path,client]
    {calls:pjt.calls(paths).map(&:to_h),results:pjt.results(paths).map(&:to_h),
     diagnostics:pjt.diagnostics(paths).map { |d,_| [d.line,d.message] },failed:pjt.failed.keys}
  end
  before = snapshot.call
  puts JSON.generate(raw:,client:File.read(File.join(dir,"filters_controller.rbs")),before:)
  data = JSON.parse(File.read(File.join(root,"permit.json")))
  scratch = File.join(root,"permit.raw")
  probe = JSON.parse(File.read(File.join(root,"permit.locations.permit")))
  raise unless probe.values_at("pid","raw") == data.values_at("pid","raw")
  raise unless data.fetch("table") == probe.fetch("scalars")
  data["probe"] = probe
  raise unless data.fetch("raw") == Digest::SHA256.file(scratch).hexdigest &&
    Digest::SHA256.hexdigest(Sigfactory::Facts.load(scratch).to_json) == boot
  api = Contracts::StrongParameters
  raise unless data["table"] == api::SCALARS && api.table(File.read(data["source"])) == data["table"]
  puts JSON.generate(boot:,data:)
  page = Struct.new(:files,:text,:output) do
    def note(**); end
    def sources = true
    def add(s) = self.output = s
  end.new({client=>controller},"")
  api.write(page)
  scalar = page.output.lines.find { _1.include?("type scalar_parameter =") } or raise
  raise unless data["owners"] == ["ActionController::Parameters"]*2 && data["params"] == "ActionController::StrongParameters"
  dispatch = lambda do |call,expected|
    before[:calls].one? { |c| c[:path] == client && c[:line] == call.message_loc.start_line &&
      c[:name].to_s == call.name.to_s && c[:reached] == [expected] }
  end
  contract = {scalar:,process:data.fetch("pid"),raw:data.fetch("raw"),source:Digest::SHA256.file(data["source"]).hexdigest,table:data["table"],owners:data["owners"]}
  if ENV["PERMIT_API"]
    require_relative "permit_result"
    raise unless PermitResult.apply(dir,data)
    api_snapshot = snapshot.call
    raise unless api_snapshot[:failed].empty? && api_snapshot[:diagnostics] == before[:diagnostics]
  end
  if ENV["SITES"]
    raise if PermitChannel.derive(source,controller,contract,boot,closed:true,dispatch:)
    model_dispatch = lambda do |call,expected|
      before[:calls].one? { |c| c[:path] == path && c[:line] == call.message_loc.start_line &&
        c[:name].to_s == call.name.to_s && c[:reached] == [expected] }
    end
    closed_private = []
    if ENV["PRIVATE_INPUT"] && File.read(File.join(dir,"filters_controller.rbs")).include?("private def extract:")
      closed_private << :extract
    end
    sites = PermitChannel.projections(source,controller,contract,boot,dispatch:,fresh:true,model_dispatch:,closed_private:,aliases:data.fetch("aliases"))
    rejected = {}
    sites = sites.select do |site|
      errors = PermitDependencies.check(site,probe,source,controller)
      rejected[site[:method]] = errors unless errors.empty?
      errors.empty?
    end
    withdrawals = PermitDependencies.withdrawals(sites,probe,source,controller)
    ctrl = File.join(dir,"filters_controller.rbs")
    text = File.read(ctrl)
    sites.each do |hit|
      if (formal = hit[:formal])
        name = Regexp.escape(hit[:method].to_s)
        text.sub!(/(private def #{name}: \()untyped (#{formal[:param]}\))/) { "#{$1}(#{formal[:input]}) #{$2}" } or raise
      end
      prior = hit[:map] ? /(?:untyped|::Array\[untyped\])/ : /untyped/
      text.sub!(/(def #{Regexp.escape(hit[:method].to_s)}: .* -> )#{prior}$/) { $1 + hit[:type] } or raise
    end
    if ENV["OVERLOAD"]
      sites.each do |hit|
        formal = hit[:formal] or next
        groups = hit[:paths].group_by { _1[:input] }
        next unless groups.size > 1 && groups.values.all? { _1.map { |p| p[:type] }.uniq.one? }
        choices = groups.map do |input,paths|
          "(#{input} #{formal[:param]}) ?{ (?) -> untyped } -> #{paths.first[:type]}"
        end
        text.sub!(/(private def #{Regexp.escape(hit[:method].to_s)}: ).*$/) { $1+choices.join("\n             | ") } or raise
      end
    end
    helpers = {}
    if ENV["HELPERS"]
      sites.flat_map { _1[:paths] }.each do |path|
        path[:edges].each do |edge|
          next unless edge[:helper]
          helpers[edge[:helper]] = edge[:input]
        end
      end
      helpers.each do |name,type|
        text.sub!(/(def #{Regexp.escape(name.to_s)}: .* -> )untyped$/) { $1+type } or raise
      end
    end
    returns = []
    if ENV["RETURN_EDGES"]
      returns = sites.flat_map { PermitChannel.return_edges(_1,controller) }
      returns.each do |edge|
        text.sub!(/(def #{Regexp.escape(edge[:method].to_s)}: .* -> )untyped$/) { $1+edge[:type] } or raise
      end
    end
    generics = {}
    if ENV["YIELD_TYPE"]
      sites.each do |site|
        via = site.dig(:map,:via) or next
        name = via[:target].split("#").last
        generic = PermitChannel.yielding_contract(site,controller,dispatch:,closed:true)
        generics[name] = generic if generic
      end
      generics.each do |name,entry|
        text.sub!(/(def #{Regexp.escape(name)}: )\(\) \?\{ \(\?\) -> untyped \} -> ::Array\[untyped\]$/) { $1 + entry[:method] } or raise
      end
    end
    decl = page.output.split("class ::Object").first + "class ::StringIO\nend\nmodule ::ActionController\n#{scalar}end\n"
    if ENV["GENERIC_INPUT"]
      if ENV["RAW_VALUE"]
        decl.sub!("module ::ActionController\n#{scalar}end", "module ::ActionController\n#{scalar}#{page.output.lines.find { _1.include?("type parameter_value =") }}end") or raise
        parameters = File.join(dir,"action_controller/parameters.rbs")
        methods = File.read(parameters)
        methods.sub!(/^(  def `\[\]`: .* -> )untyped$/) { $1+"::ActionController::parameter_value" } or raise
        File.write(parameters,methods)
      end
      row = RecordCells.shape(source,:payload)
      raise unless row[:fields].size == 1 && row[:fields].values.first[1] == :@query
      generic_text = raw.sub("class ::Criteria\n", <<~RBS)
        interface _Input[out Item]
          def []: (:q) -> Item
        end
        class ::Criteria[Item = untyped]
          #{ENV["KEYSET"] ? "def self.new: (::Hash[:page, ::Integer]) -> ::Criteria[nil]\n              | [T] (::_Input[T]) -> ::Criteria[T]" : ""}
          @query: Item?
      RBS
      generic_text.sub!("untyped input","::_Input[Item] input") or raise
      generic_text.sub!(/(def payload: .* -> )untyped$/) { $1+"{ q: Item? }" } or raise
      generic_text.sub!(/(def value: .* -> )untyped$/) { $1+"Item?" } or raise
      RBS::Parser.parse_signature(generic_text)
      File.write(file,generic_text)
    end
    File.write(ctrl,decl+text)
    after = snapshot.call
    if generic_text
      result = after[:results].find { _1[:name].to_s == "extract" }
      raise "rejected: mixed input lost String and false" if result && result[:body] == "(::Integer | nil)"
      raise "rejected: experimental generic declaration, do not count"
    end
    puts JSON.generate(sites:,generic_text:,api_snapshot:,helpers:,generics:,returns:,text:,after:,rejected:,withdrawals:)
    raise unless (generic_text || raw) == File.read(file) && after[:diagnostics] == before[:diagnostics] && after[:failed].empty?
    next
  end
  proof = PermitChannel.derive(source,controller,contract,boot,closed:true,dispatch:) or raise
  row = RecordCells.shape(source,:payload)
  fields = {proof[:field]=>proof}
  FilteredFields.choices(source,proof[:argument]).each do |name,choice|
    raise unless proof[:edges].all? { |edge| !edge[:filter] || edge.fetch(:filters).include?(choice[:key]) }
    fields[name] = choice
  end
  if ENV["NUMERIC"]
    unless ENV["OPEN_PAGE"]
      entries = {"missing"=>"::NilClass","http"=>"::String","literal"=>"::Integer"}.to_h do |id,type|
        [id,{id:,type:,exact:true,standard:true,boot:}]
      end
      profile = {closed:true,boot:,entries:,key:"page",expected:%w[missing http literal]}
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      fields.merge!(FilteredFields.numeric(source,proof,profile,env))
      raise unless fields.key?(:@page)
    end
  end
  slots = row[:fields].map do |k,(kind,name,_)|
    raise unless kind == :field
    "#{k}: #{fields.dig(name,:type) || "untyped"}"
  end.join(", ")
  declarations = fields.map { |name,w| "  #{name}: #{w[:type]}\n" }.join

  decl = page.output.split("class ::Object").first + "class ::StringIO\nend\nmodule ::ActionController\n#{scalar}end\n"
  candidate = raw.sub("untyped #{proof[:argument]}","(#{proof[:input]}) #{proof[:argument]}")
    .sub("class ::#{proof[:owner]}\n","class ::#{proof[:owner]}\n#{declarations}")
    .sub(/(def payload: .* -> )untyped$/) { "#{$1}{ #{slots} }" }
  controller_file = File.join(dir,"filters_controller.rbs")
  controller_rbs = File.read(controller_file)
  proof[:edges].each do |edge|
    next unless edge[:helper]
    controller_rbs.sub!(/(def #{Regexp.escape(edge[:helper].to_s)}: .* -> )untyped$/) { $1+edge[:input] } or raise
  end
  File.write(controller_file,controller_rbs)
  File.write(file,decl+candidate)
  mid = snapshot.call
  entry = {fields:}
  projection = RecordCells.readers({row:,entry:},source,candidate,mid.merge(bodies:mid[:results]))
  raise mid.inspect unless projection[:evidence].size == fields.size
  candidate = projection[:text]
  File.write(file,decl+candidate)
  after = snapshot.call
  puts JSON.generate(candidate:,controller_rbs:,after:,projection:,mid:)
  raise unless after[:failed].empty? && after[:diagnostics] == before[:diagnostics] && after[:calls].size == before[:calls].size
end
