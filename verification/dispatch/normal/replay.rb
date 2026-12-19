# Runs only inside the generated fixture, with a fresh local database.
require "digest"
Rails.application.eager_load!
rows = JSON.parse(File.read("sites.json")).map do |name,key,line,sha|
  model = name.constantize
  wrapper = model.method(:/)
  file,start = wrapper.source_location
  actual = File.readlines(file)[start-1,3].join.strip
  raise unless Digest::SHA256.hexdigest(actual) == sha && wrapper.owner == model.singleton_class
  raise unless model.columns_hash.fetch(key).type == :string && model.descendants.empty?
  methods = [:find_by!, :find_by, :where].map do |sym|
    m = model.method(sym)
    raise unless m.owner == ActiveRecord::Base.method(sym).owner
    [sym,m.owner.to_s]
  end
  raise unless model.method(:public_send).owner == Kernel
  source = Digest::SHA256.file(file).hexdigest
  raise unless model.optional("absent").nil?
  begin
    model.lookup!("absent")
    raise "miss returned"
  rescue ActiveRecord::RecordNotFound
  end
  record = model.create!(key => "hit")
  raise unless model.lookup!("hit").is_a?(model) && model.optional("hit").is_a?(model)
  raise unless (model / "hit").is_a?(model)
  begin
    model / "absent"
    raise "unexpected success"
  rescue ActiveRecord::RecordNotFound
  end
  model.after_find { |r| r.id = nil }
  hit = model / "hit"
  raise unless hit.id.nil? && hit.is_a?(model)
  model.after_find { model.where(key => "hit").delete_all }
  raise unless (model / "hit").is_a?(model)
  raise if model.exists?(key => "hit")
  model.after_find do
    begin
      model.define_singleton_method(:find_by) { |*| :foreign }
      raise unless (model / "again") == :foreign
    ensure
      model.singleton_class.remove_method(:find_by)
    end
  end
  model.create!(key => "again")
  raise unless (model / "again").is_a?(model)
  extension = Module.new { def take = :foreign }
  raise unless model.all.extending(extension).scoping { model.lookup!("again") } == :foreign
  raise unless model.all.extending(extension).scoping { model.optional("again") } == :foreign
  raise unless model.all.extending(extension).scoping { model / "again" } == :foreign
  {name:,key:,line:,sha:,source:,methods:,id_guaranteed:false,persistence_guaranteed:false}
end
File.write("boot.json",JSON.pretty_generate(rows))
