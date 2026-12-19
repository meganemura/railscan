require_relative "time_guard"
require "active_support/all"

def derive(body)
  tree = Prism.parse("def read; #{body}; end")
  raise unless tree.success?
  TimeGuard.derive(tree.value.statements.body.first,"sample",{"evidence"=>[]},[{},{}],{"SPAN"=>[{unit: :minute}]})
end

raise if derive("ok? && at > SPAN.ago")
raise if derive("at.present? && at&.>(SPAN.ago)")
raise if derive("at.present? && at > SPAN.ago")
Time.use_zone("UTC") do
  raise unless (Time.zone.now > 2.minutes.ago) == true
  begin
    nil.public_send(:>, 2.minutes.ago)
    raise "nil should not exit normally"
  rescue NoMethodError => e
    raise unless e.name == :>
  end
end
puts "time guard checks OK"
