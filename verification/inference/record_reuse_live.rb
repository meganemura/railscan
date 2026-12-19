# frozen_string_literal: true
require "active_record"
require "sqlite3"
require_relative "record_reuse_test"
require "tmpdir"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:owners)
ActiveRecord::Base.connection.create_table(:entries) do |t|
  t.integer :owner_id
  t.string :label
end
class Owner < ActiveRecord::Base
  has_many :entries
end
class Entry < ActiveRecord::Base
  belongs_to :owner
end
Dir.mktmpdir do |dir|
  path = File.join(dir,"entry.rb")
  File.write(path,ReuseExample::SOURCE)
  load path
  owner = Owner.create!
  reflection = Owner.reflect_on_association(:entries)
  raise unless reflection.collection? && reflection.klass == Entry
  raise unless ReuseExample.solve(File.read(path),reflection.klass.name).size == 2
  first = Entry.log(owner)
  raise unless Entry === first && first.persisted?
  raise unless Entry.log(owner).id == first.id && Entry.count == 1
  raise unless Entry.maybe(nil).nil?
  raise unless Entry.maybe(owner).id != first.id && Entry.count == 2
  raise unless Entry.external({owner:,label:"b"}).is_a?(Entry)
  foreign = Struct.new(:label).new("a")
  fake = Struct.new(:entries).new([foreign])
  raise unless Entry.log(fake).equal?(foreign)
  owner.entries.load
  owner.entries.target << foreign
  raise unless Entry.log(owner).equal?(foreign)
  puts "create/reuse/nil passed; wrong owner and contaminated cache invalidate the record result"
end

class Owner
  validate do
    @callback_self = self
  end

  def receiver_contexts
    valid?
    lexical = nil
    [1].reject! { lexical = self; false }
    [@callback_self,lexical]
  end
end
owner = Owner.new
raise unless owner.receiver_contexts.all? { _1.equal?(owner) }
