# frozen_string_literal: true
# Run only under the isolated app bundle. No subscription or thread started.
require "digest"
require "json"
Rails.application.eager_load!
loop_class = ActionCable.server.event_loop.class
abort unless loop_class == ActionCable::Connection::StreamEventLoop
executor = Concurrent::ThreadPoolExecutor
evidence = [loop_class.instance_method(:post),loop_class.instance_method(:spawn),executor.instance_method(:<<),
            ActionCable::Channel::Streams.instance_method(:stream_for),ActionCable::Channel::Streams.instance_method(:stream_from)]
records = evidence.map do |m|
  file,line = m.source_location
  {owner: m.owner.name, name: m.name, file: File.basename(file), line:, sha: Digest::SHA256.file(file).hexdigest}
end
owners = ApplicationCable::Channel.descendants.select do |klass|
  [:stream_for,:stream_from].all? { klass.instance_method(_1).owner == ActionCable::Channel::Streams }
end
File.write(ARGV.fetch(0), JSON.pretty_generate({
  channels: owners.map(&:name), executor: executor.name, loop: loop_class.name, records:,
  axioms: ["stream_for forwards to stream_from", "unsubscribe returns nil; otherwise post is last",
           "stock stream loop spawns ThreadPoolExecutor and returns executor << task",
           "ExecutorService#<< returns self on normal completion"],
  requires: ["ordinary server and connection, unmodified loop, executor and channel dispatch"], verified: false
}))
