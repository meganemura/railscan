require_relative "callback"
require "active_support"
require "active_support/testing/notification_assertions"

# Read installed sources. No target boot or evaluation of scanned source.
def inventory(file)
  source = File.binread(file)
  parsed = Prism.parse(source)
  raise file unless parsed.success?
  nodes = [parsed.value]
  sites = []
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    cb = Callback.extract(node)
    next unless cb
    sites << {file:,sha:Digest::SHA256.hexdigest(source),line:node.location.start_line,cb:,gap: :dispatch_and_entries}
  end
  sites
end

observer = Object.new.extend(ActiveSupport::Testing::NotificationAssertions)
path = observer.method(:capture_notifications).source_location.first
sites = inventory(path)
raise unless sites.any? { _1[:cb].take(2) == [:cell,:notifications] }
sites.each { puts JSON.generate(_1) }
ARGV.each do |root|
  files = Dir.glob("#{root}/**/*.rb")
  raise root if files.empty?
  found = files.flat_map { inventory(_1) }
  found.each { puts JSON.generate(_1) }
  warn [root,files.size,found.size].inspect
end

notifs = ActiveSupport::Notifications
[0,1,3].each do |count|
  events = observer.capture_notifications("dispatch4") do
    count.times { notifs.instrument("dispatch4") }
  end
  raise unless events.size == count && events.all? { ActiveSupport::Notifications::Event === _1 }
end

# Same capture body. Subscription teardown does not revoke a stored closure.
class Retainer
  attr_reader :saved
  def subscribe(_pattern,cb,monotonic:)
    @saved = cb
  end
  def unsubscribe(_token) = nil
end

original = notifs.notifier
begin
  notifs.notifier = retained = Retainer.new
  result = observer.capture_notifications("dispatch4") {}
  raise unless result.empty?
  alias_result = retained.saved.call(:foreign)
  raise unless result == [:foreign] && alias_result.equal?(result)
  alias_result << :second
  raise unless result == [:foreign,:second]
ensure
  notifs.notifier = original
end
warn "retained callback and return alias confirmed"
