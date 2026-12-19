require "active_record"
require "sqlite3"
require "json"
raise unless ActiveRecord.version.to_s == "8.1.4.1"
ActiveRecord::Base.establish_connection(adapter: "sqlite3",database: ":memory:")
db = ActiveRecord::Base.connection
db.create_table(:albums)
db.create_table(:tracks) { |t| t.integer :album_id; t.string :title }
class Track < ActiveRecord::Base
  validates :title, presence: true
  before_commit { raise ActiveRecord::Rollback if Thread.current[:cancel_commit] }
end
class Album < ActiveRecord::Base
  attr_accessor :mode
  has_many :tracks, before_remove: :on_remove, before_add: :on_add
  def on_remove(_track)
    throw :abort if mode == :stop
    raise ActiveRecord::Rollback if mode == :rollback_remove
  end
  def on_add(_track)
    raise ActiveRecord::Rollback if mode == :rollback_add
  end
end
results = {}
def album(mode=nil)
  a = Album.create!
  t = a.tracks.create!(title:"one")
  a.mode = mode
  [a,t]
end
a,t = album
results[:array] = a.tracks.replace([t]).class.name
results[:same_proxy] = a.tracks.replace(a.tracks).class.name
results[:ids] = a.public_send(:track_ids=,[t.id]).map { |x| x.class.name }
results[:syntax] = (a.track_ids = [t.id])
raise unless results[:syntax] == [t.id]
%i[delete destroy].each do |k|
  a,t = album(:stop)
  results["empty_#{k}"] = a.tracks.public_send(k)
  results["abort_#{k}"] = a.tracks.public_send(k,t)
end
%i[<< push concat].each do |k|
  a,_ = album
  results[k] = a.tracks.public_send(k,Track.new)
end
%i[rollback_add rollback_remove rollback_commit].each do |mode|
  %i[array proxy ids writer].each do |kind|
    a,t = album(mode)
    b,v = album
    begin
      Thread.current[:cancel_commit] = mode == :rollback_commit
      answer = case kind
      when :array then a.tracks.replace([v])
      when :proxy then a.tracks.replace(b.tracks)
      when :ids then a.public_send(:track_ids=,[v.id])
      when :writer then a.public_send(:tracks=,[v])
      end
    rescue ActiveRecord::RecordNotSaved => e
      answer = e
    ensure
      Thread.current[:cancel_commit] = false
    end
    results["#{mode}_#{kind}"] = [answer.class.name,t.reload.album_id == a.id,v.reload.album_id == b.id]
  end
end
raise unless results[:array] == "Array" && results[:same_proxy] == "ActiveRecord::Associations::CollectionProxy"
raise unless results[:ids] == ["Track"]
raise unless results.size == 23 && results.values[4,7].all?(&:nil?)
%i[array proxy ids writer].each do |kind|
  raise unless results["rollback_add_#{kind}"] == ["ActiveRecord::RecordNotSaved",true,true]
  raise unless results["rollback_remove_#{kind}"] == ["Array",true,false]
  raise unless results["rollback_commit_#{kind}"] == ["NilClass",true,true]
end
puts JSON.generate(results)
