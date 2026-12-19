require "action_controller"
require_relative "view_snapshot"
require_relative "helper_fixture"
class StableController < ActionController::Base
  helper HelperFixture
end
class ReplacedController < ActionController::Base
  helper HelperFixture
  _helpers.prepend(Module.new { def heading = 3 })
end
class HiddenController < ActionController::Base
  helper HelperFixture
  _helpers.prepend(Module.new { private def heading = 7 })
end
controllers = %w[StableController ReplacedController HiddenController MissingController]
methods = HelperFixture.public_instance_methods(false).sort.map do |name|
  {name:name,singleton:false,visibility:"public"}
end
raw = JSON.generate({sigfactory:69,namespaces:[{name:"HelperFixture",defined_methods:methods}],
  views:controllers.map{|owner|{owner:"::"+owner,helpers:["HelperFixture"]}}})
a = ViewSnapshot.capture(raw)
raise unless a==ViewSnapshot.capture(raw) && a[:rows].size==16
p a[:rows].group_by{|r|r[3]}.transform_values(&:size)
raise unless a[:rows].map{|r|r[3]}.tally=={"match"=>10,"hidden"=>1,"shadow"=>1,"missing"=>4}
File.open(ARGV.fetch(0),"wx"){|io|io.write(JSON.generate(a))}
