require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:policies) { _1.string :mode }
class Policy < ActiveRecord::Base
  enum :mode, %w[off verified any].index_by(&:itself), prefix:true, validate:true
  def allowed?(client)
    if mode_any?
      true
    elsif mode_verified?
      client.verified?
    else
      false
    end
  end
end
client=Object.new
def client.verified? = :unexpected
raise unless Policy.new(mode:"verified").allowed?(client)==:unexpected
raise unless Policy.new(mode:"any").allowed?(client)==true
raise unless Policy.new(mode:nil).allowed?(client)==false
raise unless Policy.new(mode:"invalid").mode_verified? == false
module OverridePredicate
  def mode_any? = :unexpected
end
Policy.prepend(OverridePredicate)
raise unless Policy.new.mode_any? == :unexpected
p ActiveRecord.version.to_s
