require "digest"
require "json"
out,base=ARGV
held=ENV.fetch("HOLD","").split(",")
src=File.read(base)
rows=[]
{"previously_new_record?"=>%w[boolean_previous_flag],"previously_persisted?"=>%w[boolean_destroy_flag ordinary_negation],"new_record?"=>%w[boolean_new_flag],"destroyed?"=>%w[boolean_destroy_flag],"persisted?"=>%w[ordinary_negation]}.each do |name,deps|
  needs=deps+%w[initialized_record ordinary_restore standard_lookup]
  active=(held & needs).empty?
  pattern=/^(  def #{Regexp.escape(name)}: .* -> )untyped$/
  raise unless src.scan(pattern).one?
  src.sub!(pattern){$1+"bool"} if active
  rows<<{name:,needs:,active:}
end
File.write("#{out}/sig/sigfactory/active_record/persistence.rbs",src)
File.write("#{out}/lifecycle-flow.json",JSON.pretty_generate({owner:"::ActiveRecord::Persistence",base:Digest::SHA256.file(base).hexdigest,rows:,held:,verified:false}))
