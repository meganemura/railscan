# frozen_string_literal: true
require_relative "concern_links"
class VolumeProbe < ActiveRecord::Base; end
class LinkProbe < ActiveRecord::Base
  belongs_to :source, polymorphic:true
  belongs_to :volume_probe
end
class RevisionProbe < ActiveRecord::Base
  belongs_to :source, polymorphic:true
  belongs_to :link_probe
end
module SharedProbe
  extend ActiveSupport::Concern
  included do
    has_one :link_probe, as: :source
    has_one :volume_probe, through: :link_probe
    has_one :revision_probe, as: :source
  end
end
src = <<~SOURCE
  def owning = volume_probe || revision_probe&.link_probe&.volume_probe
  def direct = link_probe&.volume_probe
  def backup = revision_probe&.link_probe
  def unsafe = revision_probe.link_probe
SOURCE
SharedProbe.module_eval(src)
class FirstProbe < ActiveRecord::Base
  include SharedProbe
end
class SecondProbe < ActiveRecord::Base
  include SharedProbe
end
class ThirdProbe < ActiveRecord::Base
  include SharedProbe
end
hosts = [FirstProbe,SecondProbe,ThirdProbe]
run = ->(unknown=0,closed=true) do
  Prism.parse(src).value.statements.body.map do |fn|
    ConcernLinks.derive(SharedProbe,fn,hosts,boot:"synthetic",unnamed:unknown,closed:)
  end
end
claims = run.call
require_relative "concern_dispatch"
fn = Prism.parse(src).value.statements.body.first
path = "probe.rb"
rows = [
  ["volume_probe",hosts],["revision_probe",hosts],["link_probe",[RevisionProbe]],["volume_probe",[LinkProbe]]
].each_with_index.map do |(name,owners),i|
  line = src.lines.first
  start = i == 0 ? line.index(name) : line.index("revision_probe")
  finish = line.index(name,start) + name.size
  targets = owners.map { "::#{_1.name}##{name}" }
  {"site"=>[path,Digest::SHA256.hexdigest(src),{"line"=>1,"column"=>start},{"line"=>1,"column"=>finish},name],
   "hold"=>[],"candidates"=>targets,"dependencies"=>targets.map { "body:#{_1}" }}
end
match = ->(edges,boot="synthetic") do
  ConcernDispatch.reconcile(claims.first,fn,src,path,{"rows"=>edges,"boot"=>boot})
end
raise unless match.call(rows)[:dispatch].size == 4
raise if match.call(rows,"other") || match.call(rows.drop(1)) || match.call(rows + rows)
[{"hold"=>["unknown"]},{"candidates"=>rows.first["candidates"].drop(1)},
 {"dependencies"=>[]},{"candidates"=>rows.first["candidates"]+["::Other#volume_probe"]}].each do |delta|
  raise if match.call([rows.first.merge(delta),*rows.drop(1)])
end
raise unless claims.map { _1[:rbs] } == ["def owning: () -> ::VolumeProbe?","def direct: () -> ::VolumeProbe?","def backup: () -> ::LinkProbe?","def unsafe: () -> ::LinkProbe?"]
raise unless run.call(1).none? { _1[:rbs] } && run.call(0,false).none? { _1[:rbs] }
raise unless claims.last[:contexts].values.all? { _1[:exits].one? && _1[:exits].first.last == "NoMethodError" }
raise unless claims.first(3).all? { |claim| claim[:contexts].values.all? { _1[:exits].empty? } }
puts claims.map { _1[:rbs] }.inspect
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
conn = ActiveRecord::Base.connection
conn.create_table(:volume_probes)
hosts.each { |host| conn.create_table(host.table_name) }
conn.create_table(:link_probes) do |t|
  t.references :source, polymorphic:true
  t.references :volume_probe
end
conn.create_table(:revision_probes) do |t|
  t.references :source, polymorphic:true
  t.references :link_probe
end
hosts.each do |host|
  page = host.create!
  raise unless page.owning.nil? && page.backup.nil? && page.direct.nil?
  begin
    page.unsafe
    raise "expected missing receiver"
  rescue NoMethodError => e
    raise unless e.receiver.nil? && e.name == :link_probe
  end
  previous = VolumeProbe.create!
  link = LinkProbe.create!(source:host.create!,volume_probe:previous)
  RevisionProbe.create!(source:page,link_probe:link)
  raise unless page.reload.owning == previous && page.backup == link && page.direct.nil?
  raise unless page.unsafe == link
  current = VolumeProbe.create!
  LinkProbe.create!(source:page,volume_probe:current)
  raise unless page.reload.owning == current && page.direct == current && page.backup == link
end
ThirdProbe.define_method(:revision_probe) { 1 }
raise unless run.call.map { !!_1[:rbs] } == [false,true,false,false]
raise unless run.call.first[:contexts].values.count { _1[:types] } == 2
# NilClass can return normally for :to_s. Do not drop that branch.
exits = []
node = Prism.parse("link_probe.to_s").value.statements.body.first
raise if ConcernLinks.walk(node,FirstProbe,[],exits)
raise unless exits.empty?

require_relative "concern_chain"
module ChainProbe
end
chain = <<~SOURCE
  def latest = current || fallback
  def fallback = saved&.volume_probe
  def saved = revision_probe&.link_probe
  def current = volume_probe
  def cycle_a = cycle_b
  def cycle_b = cycle_a
SOURCE
ChainProbe.module_eval(chain)
hosts.each { _1.include(ChainProbe) }
solve = ->(set) do
  ConcernChain.solve(ChainProbe,Prism.parse(chain).value.statements.body,set,boot:"test",unnamed:0,closed:true)
end
# ThirdProbe has a redefined revision_probe, so the full set cannot use saved.
raise unless solve.call(hosts).keys == [:current]
pair = hosts.first(2)
result = solve.call(pair)
raise unless result.keys == [:saved,:current,:fallback,:latest]
raise unless result[:latest][:parents][:fallback][:parents][:saved][:rbs] == "def saved: () -> ::LinkProbe?"
raise unless result[:latest][:rbs] == "def latest: () -> ::VolumeProbe?"
pair.each { |h| raise unless h.first.latest == h.first.owning }
FirstProbe.define_method(:saved) { 1 }
raise unless solve.call(pair).keys == [:current]
puts result.values.map { _1[:rbs] }.inspect
# Replay the saved snapshot, including the transitive parent evidence.
chain_nodes = Prism.parse(chain).value.statements.body
chain_rows = []
chain_nodes.first(4).each do |definition|
  definition.breadth_first_search do |node|
    if Prism::CallNode === node
      loc = node.location
      owners = case node.name
      when :saved,:current,:fallback then [ChainProbe]
      when :link_probe then [RevisionProbe]
      when :volume_probe then node.receiver ? [LinkProbe] : pair
      else pair
      end
      targets = owners.map { "::#{_1.name}##{node.name}" }
      chain_rows << {"site"=>[path,Digest::SHA256.hexdigest(chain),
        {"line"=>loc.start_line,"column"=>loc.start_column},
        {"line"=>loc.end_line,"column"=>loc.end_column},node.name.to_s],
        "hold"=>[],"candidates"=>targets,"dependencies"=>targets.map { "body:#{_1}" }}
    end
    false
  end
end
check_chain = ->(rows) do
  ConcernDispatch.reconcile(result[:latest],chain_nodes.first,chain,path,{"boot"=>"test","rows"=>rows})
end
raise unless chain_rows.size == 7 && check_chain.call(chain_rows)
chain_rows.each { |row| raise if check_chain.call(chain_rows - [row]) }
