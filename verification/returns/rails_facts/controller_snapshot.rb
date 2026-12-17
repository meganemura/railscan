# frozen_string_literal: true

require "json"
require "digest"
raise unless Rails.env.test?
Rails.application.eager_load!
files = {}
controllers = ActionController::Base.descendants.filter_map do |klass|
  next unless klass.name
  methods = (klass.instance_methods + klass.private_instance_methods).uniq
  defined = methods.filter_map do |name|
    path,line = klass.instance_method(name).source_location
    next unless path&.start_with?("#{Rails.root}/app/controllers/") && File.file?(path)
    relative = path.delete_prefix("#{Rails.root}/")
    files[relative] ||= Digest::SHA256.file(path).hexdigest
    [name,{path:relative,line:}]
  end.to_h
  next if defined.empty?
  callbacks = klass._process_action_callbacks.filter_map do |cb|
    next unless cb.kind == :before
    {method: Symbol === cb.filter ? cb.filter : nil}
  end
  {name:"::#{klass.name}",defined:,callbacks:,actions:klass.action_methods.to_a.sort}
end
%w[db/schema.rb Gemfile.lock].each { |file| files[file] = Digest::SHA256.file(Rails.root.join(file)).hexdigest }
File.open(ARGV.fetch(0),"wx") { _1.write(JSON.generate({controllers:,inputs:{files:},rails:Rails.version})) }
