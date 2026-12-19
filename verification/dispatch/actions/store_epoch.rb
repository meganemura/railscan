require_relative "store_probe"
old=ProbeRow.new(enabled:true)
first=old.method(:enabled?)
ProbeRow.reset_column_information
again=ProbeRow.new(enabled:true).method(:enabled?)
p [:reset,first.owner==again.owner,first.unbind==again.unbind,again.call]
Object.send(:remove_const,:ProbeRow)
class ProbeRow < ActiveRecord::Base
  typed_store :settings do |s|
    s.boolean :enabled, default: false
  end
end
current=ProbeRow.new(enabled:true).method(:enabled?)
raise unless again.owner.name==current.owner.name && again.owner!=current.owner
raise unless old.class!=ProbeRow && current.call
p [:reload,current.owner.name,again.owner==current.owner]
ProbeRow.prepend(Module.new { def enabled? = :changed })
raise unless ProbeRow.new.enabled? == :changed && old.enabled? == true
