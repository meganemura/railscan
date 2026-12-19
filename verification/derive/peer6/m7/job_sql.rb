require "digest"
require "prism"
require "open3"
require "json"
app,gemfile,out=ARGV
lock=File.read("#{app}/Gemfile.lock")
sha=Digest::SHA256.file(gemfile).hexdigest
raise unless sha=="bc05a2fb3ac78a6f43cbb5946679cf9db67dd30d22939ededc385cb93e120d41" && lock.include?("solid_cache (1.0.10) sha256=#{sha}")
data,status=Open3.capture2("tar","-xOf",gemfile,"data.tar.gz")
raise unless status.success?
src,status=Open3.capture2("tar","-xzOf","-","app/models/solid_cache/record.rb",stdin_data:data)
raise unless status.success?
def method_body(src,name)
  ast=Prism.parse(src)
  raise unless ast.success?
  hits=[]
  ast.value.breadth_first_search{|x|hits<<x if Prism::DefNode===x && x.name==name;false}
  raise unless hits.one?
  hits.first.body.slice
end
shard=method_body(src,:with_shard)
raise unless shard.include?("connected_to(shard: shard, role: default_role, prevent_writes: false, &block)") && shard.include?("block.call")
gem "activerecord","8.1.4.1"
gem "sqlite3","2.10.2"
require "active_record"
require "sqlite3"
%w[activerecord sqlite3].each{|n|raise unless lock.include?("#{n} (#{Gem.loaded_specs.fetch(n).version}) sha256=")}
source=File.read(File.join(Gem.loaded_specs.fetch("activerecord").full_gem_path,"lib/active_record/connection_handling.rb"))
raise unless Digest::SHA256.hexdigest(source)=="ed97b313851ccf3109f34a281cd301d0029abe2193d4b67901a4b91cea2805d0"
raise unless method_body(source,:connected_to).end_with?("with_role_and_shard(role, shard, prevent_writes, &blk)")
cleanup=method_body(source,:with_role_and_shard)
raise unless cleanup.lines.map(&:strip).last(6)==["return_value = yield","return_value.load if return_value.is_a? ActiveRecord::Relation","return_value","ensure","self.connected_to_stack.pop","end"]
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
result=ActiveRecord::Base.connection_pool.with_connection do |c|
  %w[NOOP TRUNCATE].map do |op|
    before=nil
    rows=ActiveRecord::Base.connected_to(role: :writing) do
      v=c.execute("PRAGMA wal_checkpoint(#{op})")
      before=[v,v.map(&:dup)]
      v
    end
    raise unless rows.equal?(before.first) && rows==before.last && Array===rows && rows.one?
    raise unless Hash===rows.first && rows.first.keys.sort==%w[busy checkpointed log] &&
      rows.first.values.all?{|x|Integer===x}
    [op,rows]
  end
end
p result
File.write(out,JSON.generate({shard:,cleanup:,result:,sqlite:SQLite3::SQLITE_VERSION}))
