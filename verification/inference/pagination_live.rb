# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
source = <<~APP
  class Slice
    attr_reader :page, :orders
    def initialize
      @page = 1
    end
    def per_page = 20
    def fetch
      query = Order.where(status: :pending)
      store(query.limit(per_page).offset((page - 1) * per_page).to_a)
    end
    def store(rows)
      @orders = rows
    end
    private :store
    def self.cold = allocate
  end
APP
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/slice.rb"
  File.write(File.join(root,path),source)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  file = File.join(root,"sig/sigfactory/slice.rbs")
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  raw = File.read(file)
  puts JSON.generate(raw:,boot:)
  snapshot = lambda do
    project = Shop.project(root)
    project.returning_nil(true)
    {calls:project.calls([path]).map(&:to_h),diagnostics:project.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:project.failed.keys}
  end
  before = snapshot.call
  puts JSON.generate(before)
  runner = <<~APP
    relation = Order.where(status: :pending)
    owners = [:limit,:offset,:to_a].to_h { |name| [name,relation.method(name).owner.name] }
    raise unless Slice.new.fetch.all? { |o| o.is_a?(Order) } && Slice.new.orders.nil? && Slice.cold.page.nil?
    File.write("owners.json",JSON.generate(columns:Order.column_names,owners:owners,model:relation.klass.name,where:Order.method(:where).owner.name))
  APP
  output,ok = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless ok.success?
  raise unless File.file?(File.join(root,"owners.json"))
  puts File.read(File.join(root,"owners.json"))
  require_relative "pagination"
  live = JSON.parse(File.read(File.join(root,"owners.json")),symbolize_names:true)
  live[:owners] = live[:owners].transform_keys(&:to_s)
  tree = Prism.parse(source).value
  node = tree.breadth_first_search { |n| Prism::CallNode === n && n.name == :to_a }
  facts = live.merge(boot:,source:Digest::SHA256.hexdigest(source),closed:true,standard:true,origin:node.location.start_offset)
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
  sites = {}
  nodes = [node]
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    next unless Prism::CallNode === n && %i[page per_page].include?(n.name)
    calls = before[:calls].select { |c| c[:line] == n.location.start_line && c[:name].to_s == n.name.to_s }
    raise unless calls.any? && calls.all? { _1[:reached] == ["::Slice##{n.name}"] }
    sites[[n.location.start_offset,n.location.end_offset,n.name]] = {boot:,complete:true,id:n.name,type:n.name == :page ? "::Integer?" : "::Integer"}
  end
  proof = Pagination.materialize(node,source,boot,facts,sites,builder) or raise
  raise if Pagination.materialize(node,source,boot,facts.merge(closed:false),sites,builder)
  raise if Pagination.materialize(node,source,boot,facts.merge(columns:[]),sites,builder)
  raise if Pagination.materialize(node,source,boot,facts.merge(owners:live[:owners].merge("limit"=>"Custom")),sites,builder)
  raise if Pagination.materialize(node,source,boot,facts,{},builder)
  type = proof[:normal]
  text = raw.sub("  private def store: (untyped rows)", "  @orders: #{type}?\n  private def store: (#{type} rows)")
    .gsub(/(def (?:store|fetch): .* -> )untyped$/) { $1+type }
    .sub(/(def orders: .* -> )untyped$/) { $1+type+"?" }
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  puts JSON.generate(text:,proof:,after:snapshot.call)
  File.write(file,raw)
  raise unless before == snapshot.call
  if ENV["RELATION"]
    base = File.dirname(file)
    api = File.join(base,"active_record/query_methods.rbs")
    model = File.join(base,"order.rbs")
    query = File.read(api)
    order = File.read(model)
    # This is a temporary checker experiment. A shared module cannot
    # promise self to proxies, arbitrary subclasses or extended scopes.
    q = query.gsub(/(def (?:limit|offset): .* -> )untyped$/) { $1+"self" }
    o = order.sub(/(class ::Order::ActiveRecord_Relation .*?def to_a: [^\n]* -> )untyped$/m) { $1+type }
    raise unless query != q && order != o
    File.write(file,text)
    File.write(api,q)
    File.write(model,o)
    puts JSON.generate(relation:snapshot.call)
    File.write(api,query)
    File.write(model,order)
    File.write(file,raw)
    raise unless before == snapshot.call
  end
end
