# frozen_string_literal: true

require "digest"
require "json"
Rails.application.eager_load!
jobs = ActiveJob::Base.descendants.filter_map do |k|
  next unless k.name && k.method(:perform_later).owner == ActiveJob::Enqueuing::ClassMethods
  m = k.instance_method(:perform)
  next unless m.owner == k && m.parameters.size == 1 && m.parameters.first.first == :req
  file,line = m.source_location
  next unless file&.start_with?("#{Rails.root}/app/jobs/")
  ["::#{k.name}",{parameter:m.parameters.first.last,file:file.delete_prefix("#{Rails.root}/"),line:,sha:Digest::SHA256.file(file).hexdigest}]
end.to_h
models = ActiveRecord::Base.descendants.filter_map do |k|
  "::#{k.name}" if k.name && !k.abstract_class? && k.ancestors.include?(GlobalID::Identification)
end
File.write(ARGV.fetch(0),JSON.pretty_generate({jobs:,models:models.sort}))
