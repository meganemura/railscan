require "json"
require "digest"
out,base=ARGV
pins=Dir["#{out}/app/controllers/messages_controller.rb"].to_h{|p|[p,Digest::SHA256.file(p).hexdigest]}
raise unless pins.values==["0177eef0abefa6f61a6e6f314484ff3e6ac4da4a2b5e70b34d88c9fdec2d7a83"]
held=ENV.fetch("HOLD","").split(",")
needs={"cache"=>%w[configured_store ordinary_cache_lookup],"write"=>%w[write_boolean_or_nil],"delete"=>%w[delete_boolean_or_nil],"show"=>%w[normal_tail]}
active=needs.transform_values{|v|(held & v).empty?}
%w[delete write].each{|k|active[k]&&=active["cache"]}
active["show"]&&=active["delete"]
rails=File.read("#{base}/rails.rbs")
messages=File.read("#{base}/messages_controller.rbs")
if active["cache"]
  raise unless rails.sub!(/^(  def self.cache: .* -> )untyped$/){$1+"::_DispatchCache"}
  rails<< <<~RBS

    interface _DispatchCache
      def read: (untyped, **untyped) -> untyped
      def fetch: (untyped, **untyped) ?{ (?::String, ?untyped) -> untyped } -> untyped
      def write: (untyped, untyped, **untyped) -> #{active["write"] ? "bool?" : "untyped"}
      def delete: (untyped, **untyped) -> #{active["delete"] ? "bool?" : "untyped"}
    end
  RBS
end
if active["show"]
  raise unless messages.sub!(/^(  def show: .* -> )untyped$/){$1+"bool?"}
end
File.write("#{out}/sig/sigfactory/rails.rbs",rails)
File.write("#{out}/sig/sigfactory/messages_controller.rbs",messages)
File.write("#{out}/store-flow.json",JSON.pretty_generate({pins:,held:,needs:,active:,edges:{show:"delete",delete:"cache",write:"cache"},verified:false}))
