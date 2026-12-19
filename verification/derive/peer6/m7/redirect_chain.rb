require_relative "forward_catalog"
dir,out=ARGV
# Isolated lexical environment, no network or Rails boot.
module ActiveSupport
  module Notifications
    def self.instrument(*)
      yield({})
    end
  end
end
outer=:redirect_to
inner=:_extract_redirect_to_status
sources={
  "Instrumentation"=>"f7b3a80bb08ed39e03a4f103bac2c2619d0fc34437517895cb7bc1ad68666298",
  "Flash"=>"2f4eebaf1bd67cf6e52c65b829b785990e3b0bf6fa75198b0d9dba50eba0447f",
  "Redirecting"=>"a0a65fbe59e6e0648a355f4d1e2eba42fa410da50ee0a8e3373e0d1016fe0675"
}
mods={}
ids={}
sources.each do |label,digest|
  file="#{dir}/#{label.downcase}.rb"
  tree=Prism.parse(pin(file,digest))
  raise unless tree.success?
  nodes=[tree.value]
  nodes.each{|x|nodes.concat(x.compact_child_nodes)}
  m=mods[label]=Module.new
  (label=="Redirecting" ? [outer,inner] : [outer]).each do |name|
    ds=nodes.grep(Prism::DefNode).select{|x|!x.receiver && x.name==name}
    raise unless ds.one?
    d=ds.first
    m.module_eval(d.slice,file,d.location.start_line)
    m.send(:private,name) if label=="Flash" || name==inner
    ids[m.instance_method(name)]=Digest::SHA256.hexdigest(d.slice)
  end
end
klass=Class.new do
  attr_accessor :response_body,:location,:status
  def self._flash_types = []
  def response = self
  def filtered_location = location
  def request = nil
  def _compute_redirect_to_location(*) = "/"
  def _ensure_url_is_http_header_safe(*) = nil
  def _enforce_open_redirect_protection(s,**) = s
end
mods.values.reverse_each{|m|klass.include(m)}
snapshot=lambda do
  [outer,inner].map do |name|
    entries=[]
    m=klass.instance_method(name)
    while m
      origin=m.owner
      token=ids.fetch(origin.instance_method(name)){"replaced"}
      entries<<{owner:mods.key(origin),selector:m.original_name.to_s,token:,hidden:origin.private_instance_methods(false).include?(name)}
      m=m.super_method
    end
    entries
  end
end
cases=[]
probe=lambda do |expected|
  chain=snapshot.call
  value=klass.new.send(outer,"/")
  raise value.inspect unless value==expected && value.class==expected.class
  cases<<{outer:chain.first,inner:chain.last,observed:value.class.name}
end
probe.call(302)
mods.fetch("Instrumentation").module_eval do
  private
  def _extract_redirect_to_status(*) = "302"
end
probe.call("302")
mods.fetch("Instrumentation").send(:remove_method,inner)
mods.fetch("Redirecting").module_eval do
  private
  def _extract_redirect_to_status(*) = "302"
end
probe.call("302")
File.write(out,JSON.generate(cases))
p cases.map{|x|[x[:inner].first,x[:observed]]}
