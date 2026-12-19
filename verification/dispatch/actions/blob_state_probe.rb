require "active_record"
require "active_storage"
require "active_storage/attached"
require "active_storage/attached/one"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
  create_table(:payloads)
  create_table(:links){|t|t.references :payload,null:false,foreign_key:true}
end
class Payload < ActiveRecord::Base
end
class Link < ActiveRecord::Base
  belongs_to :blob,class_name:"Payload",foreign_key: :payload_id
end
Host=Struct.new(:image_attachment,:attachment_changes)
payload=Payload.create!
link=Link.create!(blob:payload)
host=Host.new(Link.find(link.id),{})
proxy=ActiveStorage::Attached::One.new("image",host)
raise unless proxy.attached? && proxy.blob==payload
host.image_attachment.blob=nil
raise unless proxy.attached? && proxy.blob.nil? && Link.find(link.id).blob==payload
host.image_attachment=Link.new(blob:Payload.new)
raise unless proxy.attached? && proxy.blob.new_record?
host.image_attachment=Link.new
raise unless proxy.attached? && proxy.blob.nil?
host.image_attachment=nil
raise if proxy.attached? || proxy.blob
puts "loaded, dirty, fresh with and without target, absent: OK"

# Real proxy and change object, simulated association writer and purge.
require "active_storage/attached/changes/purge_one"
class EphemeralLink
  def purge
    :discarded
  end
  def blob
    :payload
  end
end
host.image_attachment=EphemeralLink.new
raise unless proxy.attached?
raise unless proxy.purge.nil? && !proxy.attached?
host.image_attachment=EphemeralLink.new
raise unless proxy.attached?
def host.image_attachment=(value)
  :ignored
end
raise unless proxy.purge==:ignored && proxy.attached?
puts "normal reset and writer override checked"
