require "set"
require "json"
require "digest"
file = File.expand_path("sigfactory/reflect.rb",ARGV.fetch(0))
raise unless Digest::SHA256.file(file).hexdigest=="6b2b7cb4eabd840a6344a3d93a61c3f445a8cdaab98d3214fea4100d3107da1b"
require file
module Visible
  def value = "ok"
end
class Host
  def self._helpers = @helpers
  def self.setup(kind)
    @helpers = Module.new { include Visible }
    case kind
    when :override
      @helpers.prepend(Module.new { def value = 1 })
    when :private
      @helpers.prepend(Module.new { private def value = 1 })
    when :undef
      @helpers.prepend(Module.new { include Visible; undef_method :value })
    end
  end
end
probe = Sigfactory::Reflect::Namespaces.allocate
probe.instance_variable_set(:@classes,[Host])
def probe.app_module?(name) = name=="Host"
results = [:ordinary,:override,:private,:undef].map do |kind|
  Host.setup(kind)
  facts = probe.send(:views,["Visible"],[],[])
  klass = Class.new { include Host._helpers }
  method = klass.instance_method(:value) if klass.public_method_defined?(:value)
  [facts,method && method.owner==Visible,method && klass.new.public_send(:value)]
end
raise results.inspect unless results.map(&:first).uniq.one? && results.first.first.size==1 &&
  results.map{|r|r.drop(1)}==[[true,"ok"],[false,1],[nil,nil],[nil,nil]]
puts JSON.generate(results)
