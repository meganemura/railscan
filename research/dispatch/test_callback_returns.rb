require "action_controller"
require "digest"
host=Class.new(ActionController::Base)
%i[before_action skip_before_action _insert_callbacks].each do |name|
  method=host.method(name)
  path,line=method.source_location
  p [name,method.owner,line,Digest::SHA256.file(path).hexdigest]
end
[{}, {only: :show}, {only: %i[index show]}].each do |opts|
  raise unless host.before_action(:demo,**opts)==[:demo]
  raise unless host.skip_before_action(:demo,**opts)==[:demo]
end
raise unless Proc===host.before_action { nil }.first
begin
  host.skip_before_action(:absent)
  raise "missing callback should raise"
rescue ArgumentError
end
